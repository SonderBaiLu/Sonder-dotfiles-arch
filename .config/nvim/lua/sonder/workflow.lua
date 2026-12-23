-- 导航和文档显示。大纲按需打开，Markdown 预览只切换当前缓冲区。
return {
  {
    "stevearc/aerial.nvim",
    version = "4.*",
    cmd = { "AerialOpen", "AerialToggle" },
    keys = {
      { "<leader>co", function()
        require("sonder.docks").close_right_pi()
        vim.cmd.AerialToggle("right")
      end, desc = "切换代码大纲" },
    },
    opts = {
      -- Vue 的语言服务能提供模板和 script setup 内的符号。
      backends = { vue = { "lsp", "treesitter" } },
      lsp = { priority = { vue_ls = 20 } },
      layout = {
        min_width = 17, max_width = { 26, 0.24 },
        win_opts = { winbar = "%#SonderPanelHeading#  代码大纲%=", winhl = "Normal:SonderPanel,EndOfBuffer:SonderPanelEnd" },
      },
      nerd_font = vim.g.sonder_nerd_font,
      post_jump_cmd = false,
    },
  },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    version = "8.*",
    ft = "markdown",
    keys = {
      { "<leader>tm", "<cmd>RenderMarkdown buf_toggle<CR>", ft = "markdown", desc = "切换 Markdown 渲染" },
    },
    opts = {
      enabled = false,
      render_modes = { "n" },
      max_file_size = 1,
      ignore = function(buf) return vim.bo[buf].buftype ~= "" end,
      sign = { enabled = false },
      latex = { enabled = false },
    },
    init = function()
      -- 提前注册，补上快速切换时漏掉的缓冲区事件。只刷新已经开启渲染的文件。
      vim.api.nvim_create_autocmd("ModeChanged", {
        group = vim.api.nvim_create_augroup("SonderMarkdownMode", { clear = true }),
        pattern = { "n:*", "*:n" },
        callback = function(ev)
          local markdown = package.loaded["render-markdown"]
          if markdown and vim.bo[ev.buf].filetype == "markdown" and markdown.get(ev.buf) then
            markdown.render({ buf = ev.buf, event = ev.event })
          end
        end,
      })
    end,
  },
}
