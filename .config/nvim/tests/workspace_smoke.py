"""Test the docked terminals and SQLite workspace with an embedded Neovim UI."""

import argparse
from contextlib import closing
import json
import os
from pathlib import Path
import queue
import shutil
import sqlite3
import subprocess
import sys
from tempfile import TemporaryDirectory
import threading
import time
from urllib.parse import quote

try:
    import msgpack
except ImportError:
    from pip._vendor import msgpack


CONFIG = Path(__file__).resolve().parents[1]
WIDTH, HEIGHT = 128, 36
PI_FIXTURE = """import os
import sys

print('PI_TTY', sys.stdin.isatty(), sys.stdout.isatty(), flush=True)
print('PI_CWD_MATCH', os.path.samefile(os.getcwd(), sys.argv[1]), flush=True)
for line in sys.stdin:
    print('PI_REPLY', line.strip(), flush=True)
"""
INJECT_PI = """lua
package.loaded['sonder.pi'] = {
  command = function()
    return { vim.env.SONDER_SMOKE_PYTHON, '-u', vim.env.SONDER_SMOKE_PI, vim.env.SONDER_SMOKE_PROJECT }
  end,
}
"""
WINDOWS = """
local result = { mode = vim.api.nvim_get_mode().mode, current = vim.api.nvim_get_current_win(), windows = {} }
for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
  local buf = vim.api.nvim_win_get_buf(win)
  result.windows[#result.windows + 1] = {
    win = win, buf = buf, name = vim.api.nvim_buf_get_name(buf), ft = vim.bo[buf].filetype,
    job = vim.b[buf].terminal_job_id, position = vim.api.nvim_win_get_position(win),
    relative = vim.api.nvim_win_get_config(win).relative,
    lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false),
  }
end
return result
"""


class Editor:
    def __init__(self, executable, env, cwd, source):
        self.process = subprocess.Popen(
            [executable, '--embed', '-n', '-i', 'NONE', '--cmd', ' '.join(INJECT_PI.splitlines()), str(source)],
            cwd=cwd, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0),
        )
        self.sequence = 0
        self.messages = queue.Queue()
        threading.Thread(target=self.read, daemon=True).start()

    def read(self):
        parser = msgpack.Unpacker(raw=False, strict_map_key=False)
        try:
            while chunk := self.process.stdout.read1(65536):
                parser.feed(chunk)
                for message in parser:
                    if message[0] == 1:
                        self.messages.put(message)
        finally:
            self.messages.put(None)

    def send(self, message):
        self.process.stdin.write(msgpack.packb(message, use_bin_type=True))
        self.process.stdin.flush()

    def call(self, method, *args):
        self.sequence += 1
        self.send([0, self.sequence, method, args])
        response = self.messages.get(timeout=15)
        if response is None:
            raise RuntimeError(f'Neovim exited during {method}')
        _, sequence, error, value = response
        assert sequence == self.sequence, response
        if error is not None:
            raise RuntimeError(f'{method}: {error}')
        return value

    def lua(self, code, *args):
        return self.call('nvim_exec_lua', code, args)

    def keys(self, keys):
        assert self.call('nvim_input', keys) == len(keys), f'incomplete input for {keys!r}'

    def close(self):
        try:
            if self.process.poll() is None:
                self.lua("""
                  local jobs = {}
                  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
                    local job = vim.b[buf].terminal_job_id
                    if job and vim.fn.jobstop(job) == 1 then jobs[#jobs + 1] = job end
                  end
                  if #jobs > 0 then vim.fn.jobwait(jobs, 3000) end
                """)
                self.send([2, 'nvim_command', ['qa!']])
            self.process.wait(timeout=5)
        finally:
            if self.process.poll() is None:
                self.process.kill()
                self.process.wait()


def wait_for(editor, description, probe, timeout=8):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = probe()
        if value:
            return value
        time.sleep(0.05)
    messages = editor.call('nvim_exec2', 'messages', {'output': True})['output']
    raise AssertionError(f'{description}\n{messages}')


def normalized_path(value):
    return os.path.normcase(os.path.realpath(value.strip()))


def check_terminals(editor, project):
    source_win = editor.lua('return vim.api.nvim_get_current_win()')
    source_buf = editor.call('nvim_get_current_buf')
    cursor = [3, 2]
    editor.call('nvim_win_set_cursor', source_win, cursor)

    def focused_source():
        return (
            editor.lua('return vim.api.nvim_get_current_win()') == source_win
            and editor.call('nvim_get_current_buf') == source_buf
            and editor.call('nvim_win_get_cursor', source_win) == cursor
        )

    def pane(position):
        windows = editor.lua(WINDOWS)['windows']
        edit = next(win for win in windows if win['win'] == source_win)
        for win in windows:
            if not win.get('job') or win['relative']:
                continue
            row, col = win['position']
            if position == 'right' and row == edit['position'][0] and col > edit['position'][1]:
                return win
            if position == 'bottom' and row > edit['position'][0] and col == edit['position'][1]:
                return win
        return None

    def lines(window):
        return editor.call('nvim_buf_get_lines', window['buf'], 0, -1, False)

    def normal_mode():
        if editor.call('nvim_get_mode')['mode'].startswith('t'):
            editor.keys(r'<C-\><C-n>')
            wait_for(editor, 'terminal did not leave input mode', lambda: editor.call('nvim_get_mode')['mode'].startswith('n'))

    def show(key, position):
        editor.keys(key)
        return wait_for(editor, f'{key!r} did not open a docked {position} terminal', lambda: pane(position))

    def hide(key, position, window):
        normal_mode()
        editor.keys(key)
        wait_for(editor, f'{key!r} did not hide {position} and restore the editor', lambda: not pane(position) and focused_source())
        assert editor.lua('return vim.api.nvim_buf_is_valid(...)', window['buf']), 'hiding deleted the terminal buffer'
        assert editor.lua('return vim.fn.jobwait({ ... }, 0)[1]', window['job']) == -1, 'hiding stopped the terminal job'

    def resume(key, position, original):
        window = show(key, position)
        assert (window['buf'], window['job']) == (original['buf'], original['job']), 'reopening replaced a terminal session'
        return window

    def send(window, text):
        editor.call('nvim_chan_send', window['job'], text + '\r')

    def focus_with(key, target):
        editor.keys(key)
        wait_for(editor, f'{key} did not focus window {target}', lambda: editor.lua('return vim.api.nvim_get_current_win()') == target)

    def size(window, axis):
        return editor.call('nvim_win_get_' + axis, window)

    pi = show(' na', 'right')
    wait_for(editor, 'Pi test process did not get real terminal input/output', lambda: any('PI_TTY True True' in line for line in lines(pi)))
    wait_for(editor, 'Pi did not start in the spaced project path', lambda: any('PI_CWD_MATCH True' in line for line in lines(pi)))
    wait_for(editor, 'Pi did not enter terminal input mode', lambda: editor.call('nvim_get_mode')['mode'] == 't')
    pi_width = size(pi['win'], 'width')
    editor.keys('<C-S-Right>')
    wait_for(editor, 'could not widen Pi from terminal input mode', lambda: size(pi['win'], 'width') == pi_width + 2)
    editor.keys('<C-S-Left>')
    wait_for(editor, 'could not narrow Pi again', lambda: size(pi['win'], 'width') == pi_width)
    focus_with('<M-Left>', source_win)
    assert focused_source(), 'jumping from Pi moved the source cursor'
    focus_with('<M-Right>', pi['win'])
    send(pi, 'pi-before-hide')
    wait_for(editor, 'Pi input did not reach the terminal process', lambda: any('PI_REPLY pi-before-hide' in line for line in lines(pi)))
    hide(' na', 'right', pi)
    pi = resume(' na', 'right', pi)
    assert any('PI_REPLY pi-before-hide' in line for line in lines(pi)), 'reopening lost Pi terminal output'
    hide(' na', 'right', pi)

    shell = show(' nt', 'bottom')
    shell_height = size(shell['win'], 'height')
    assert 4 <= shell_height <= 7, f'bottom shell opened at {shell_height} rows'
    wait_for(editor, 'shell did not enter terminal input mode', lambda: editor.call('nvim_get_mode')['mode'] == 't')
    editor.keys('<C-S-Up>')
    wait_for(editor, 'could not enlarge shell from terminal input mode', lambda: size(shell['win'], 'height') == shell_height + 2)
    editor.keys('<C-S-Down>')
    wait_for(editor, 'could not shrink shell again', lambda: size(shell['win'], 'height') == shell_height)
    editor.keys('<F8>')
    wait_for(editor, 'F8 did not enlarge the shell', lambda: size(shell['win'], 'height') > shell_height + 2)
    editor.keys('<F8>')
    wait_for(editor, 'second F8 did not restore the shell height', lambda: size(shell['win'], 'height') == shell_height)
    editor.keys('<F8>')
    wait_for(editor, 'F8 did not enlarge the shell again', lambda: size(shell['win'], 'height') > shell_height + 2)
    focus_with('<M-Up>', source_win)
    assert size(shell['win'], 'height') == shell_height, 'jumping from the zoomed shell did not restore the layout'
    assert focused_source(), 'jumping from the shell moved the source cursor'
    pi = resume(' na', 'right', pi)
    focus_with('<M-Left>', source_win)
    edit_height = size(source_win, 'height')
    edit_width = size(source_win, 'width')
    editor.keys('<F8>')
    wait_for(editor, 'F8 did not enlarge the editor in both directions', lambda: size(source_win, 'height') > edit_height and size(source_win, 'width') > edit_width)
    editor.keys('<F8>')
    wait_for(editor, 'F8 did not restore editor dimensions', lambda: size(source_win, 'height') == edit_height and size(source_win, 'width') == edit_width)
    hide(' na', 'right', pi)
    focus_with('<M-Down>', shell['win'])
    shell_option = editor.lua('return vim.o.shell').lower()
    if 'powershell' in shell_option or 'pwsh' in shell_option:
        pwd = '(Get-Location).Path'
    elif os.name == 'nt' and 'cmd' in shell_option:
        pwd = 'cd'
    else:
        pwd = 'pwd'
    send(shell, pwd)
    wait_for(editor, 'shell did not start in the spaced project path', lambda: any(normalized_path(line) == normalized_path(str(project)) for line in lines(shell)))
    send(shell, 'echo SONDER_SHELL_OUTPUT')
    sent = lambda: any(line.strip() == 'SONDER_SHELL_OUTPUT' for line in lines(shell))
    wait_for(editor, 'interactive shell did not return terminal output', sent)
    hide(' nt', 'bottom', shell)
    shell = resume(' nt', 'bottom', shell)
    assert sent(), 'reopening lost shell output'
    hide(' nt', 'bottom', shell)
    assert focused_source(), 'the terminal toggles changed the source location'
    print('Docked PTY: right Pi and bottom shell retained jobs, output, working directory and code focus', flush=True)
    print('Window shortcuts: navigated from terminal input, resized both axes, and zoomed and restored the compact shell', flush=True)


def check_sql(editor):
    assert editor.lua('return vim.g.loaded_dbui == nil and vim.g.loaded_dadbod == nil'), 'database plugins loaded before the mapping'
    editor.keys(' db')

    def buffer_with_filetype(filetype):
        return next((win for win in editor.lua(WINDOWS)['windows'] if win['ft'] == filetype), None)

    def drawer_line(text):
        drawer = buffer_with_filetype('dbui')
        if drawer:
            for index, line in enumerate(drawer['lines'], start=1):
                if text in line:
                    return drawer['win'], index
        return None

    def enter_on(text):
        win, line = wait_for(editor, f'SQL drawer did not show {text}', lambda: drawer_line(text))
        editor.call('nvim_set_current_win', win)
        editor.call('nvim_win_set_cursor', win, [line, 0])
        editor.keys('<CR>')

    wait_for(editor, 'Space db did not open the SQLite drawer', lambda: drawer_line('Workspace SQLite'))
    if not drawer_line('New query'):
        enter_on('Workspace SQLite')
    if not drawer_line('sonder_items'):
        enter_on('Tables')
    wait_for(editor, 'drawer did not list the SQLite fixture table', lambda: drawer_line('sonder_items'))
    enter_on('New query')
    wait_for(editor, 'SQLite New query did not open a SQL buffer', lambda: editor.lua('return vim.bo.filetype') == 'sql')
    editor.call('nvim_buf_set_lines', 0, 0, -1, False, ['SELECT city, value FROM sonder_items ORDER BY value;'])
    editor.keys(' S')

    def query_result():
        result = buffer_with_filetype('dbout')
        if result:
            text = '\n'.join(result['lines'])
            return all(item in text for item in ('alpha', '10', 'beta', '20'))
        return False

    wait_for(editor, 'SQLite query did not return alpha/10 and beta/20 in dbout', query_result)
    save_location = Path(editor.lua('return vim.g.db_ui_save_location'))
    assert not (save_location / 'connections.json').exists(), 'injected SQLite connection was saved'
    print('SQLite: Space db opened the drawer, and Space Shift+S returned both rows', flush=True)


def check_explorer_from_query(editor, project):
    editor.lua("""
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'sql' then
          vim.api.nvim_set_current_win(win)
          break
        end
      end
    """)
    editor.keys(' e')
    cwd = wait_for(editor, 'could not switch from the SQL query to the project tree', lambda: editor.lua("""
      local explorer = Snacks.picker.get({ source = 'explorer' })[1]
      return explorer and explorer:cwd()
    """))
    assert normalized_path(cwd) == normalized_path(str(project)), f'explorer opened in {cwd}'
    print('Narrow workbench: switched from SQL to the original project without dismissing a prompt', flush=True)


def prepare_environment(root, project, database, args):
    env = os.environ.copy()
    app = args.appname
    env.update({
        'NVIM_APPNAME': app,
        'XDG_CONFIG_HOME': str(root / 'config'),
        'XDG_DATA_HOME': str(args.data_home or root / 'data'),
        'XDG_CACHE_HOME': str(root / 'cache'),
        'XDG_STATE_HOME': str(root / 'state'),
        'SONDER_IME': '0',
        'SONDER_SMOKE_PYTHON': sys.executable,
        'SONDER_SMOKE_PI': str(project / 'fake pi.py'),
        'SONDER_SMOKE_PROJECT': str(project),
        'DBUI_NAME': 'Workspace SQLite',
        'DBUI_URL': 'sqlite:' + quote(database.as_posix(), safe='/:'),
    })
    config = root / 'config' / app
    shutil.copytree(CONFIG, config, ignore=shutil.ignore_patterns('tests'))
    return env


def install_pinned_plugins(executable, env, cwd):
    pins = json.loads((CONFIG / 'lazy-lock.json').read_text(encoding='utf-8'))
    subprocess.run(
        [executable, '--headless', '-n', '-i', 'NONE', '+Lazy! restore', '+qa!'],
        env=env, cwd=cwd, check=True, timeout=300,
    )
    app_data = env['NVIM_APPNAME'] + ('-data' if os.name == 'nt' else '')
    lazy = Path(env['XDG_DATA_HOME']) / app_data / 'lazy'
    for name in ('lazy.nvim', 'snacks.nvim', 'vim-dadbod', 'vim-dadbod-ui'):
        installed = subprocess.check_output(['git', '-C', str(lazy / name), 'rev-parse', 'HEAD'], text=True).strip()
        assert installed == pins[name]['commit'], f'{name}: expected {pins[name]["commit"]}, installed {installed}'


def run(args):
    executable = shutil.which(args.nvim)
    assert executable, 'Neovim must be on PATH'
    assert shutil.which('sqlite3'), 'sqlite3 must be on PATH for Dadbod'
    with TemporaryDirectory(prefix='neovim workspace smoke ') as location:
        root = Path(location)
        project = root / 'project with spaces'
        project.mkdir()
        source = project / 'routes.txt'
        source.write_text('Routes\n\n  /notes\n', encoding='utf-8')
        (project / 'fake pi.py').write_text(PI_FIXTURE, encoding='utf-8')
        database = project / 'local query.sqlite3'
        with closing(sqlite3.connect(database)) as connection, connection:
            connection.execute('CREATE TABLE sonder_items (city TEXT, value INTEGER)')
            connection.executemany('INSERT INTO sonder_items VALUES (?, ?)', [('alpha', 10), ('beta', 20)])

        env = prepare_environment(root, project, database, args)
        if args.bootstrap:
            install_pinned_plugins(executable, env, root)
        editor = Editor(executable, env, root, source)
        try:
            editor.call('nvim_ui_attach', WIDTH, HEIGHT, {'ext_linegrid': True, 'rgb': True})
            wait_for(editor, 'source did not open in the real configuration', lambda: editor.lua('return vim.bo.filetype') == 'text')
            check_terminals(editor, project)
            editor.call('nvim_ui_try_resize', 86, HEIGHT)
            check_sql(editor)
            check_explorer_from_query(editor, project)
        finally:
            editor.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--bootstrap', action='store_true', help='install plugins at committed lock revisions')
    parser.add_argument('--data-home', type=lambda path: Path(path).resolve(), help='reuse a preinstalled isolated XDG data root')
    parser.add_argument('--appname', default='nvim-workspace-smoke', help='select the application under the optional XDG data root')
    parser.add_argument('--nvim', default='nvim', help='Neovim executable')
    run(parser.parse_args())
