-- Dadbod UI 管理连接、表和查询结果，使用系统提供的数据库客户端。
return {
  {
    "kristijanhusak/vim-dadbod-ui",
    dependencies = { { "tpope/vim-dadbod", cmd = "DB" } },
    cmd = { "DBUI", "DBUIToggle", "DBUIAddConnection", "DBUIFindBuffer" },
    keys = {
      { "<leader>db", function() require("sonder.docks").database() end, desc = "切换数据库工作区" },
    },
    init = function()
      vim.g.db_ui_save_location = vim.fs.joinpath(vim.fn.stdpath("data"), "sonder-dbui")
      vim.g.db_ui_use_nerd_fonts = vim.g.sonder_nerd_font and 1 or 0
      vim.g.db_ui_winwidth = 28
      vim.g.db_ui_execute_on_save = 0
      vim.api.nvim_create_autocmd("User", {
        group = vim.api.nvim_create_augroup("SonderDatabase", { clear = true }),
        pattern = "DBUIOpened",
        callback = function()
          local previous = vim.fn.win_getid(vim.fn.winnr("#"))
          if previous ~= 0 and vim.api.nvim_win_is_valid(previous) then
            local buf = vim.api.nvim_win_get_buf(previous)
            if vim.bo[buf].buftype == "" and not vim.b[buf].dbui_db_key_name then
              vim.t.sonder_database_source = buf
            end
          end
          require("sonder.docks").close_explorer()
        end,
      })
    end,
  },
}
