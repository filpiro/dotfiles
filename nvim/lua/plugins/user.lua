return {
  -- Show dotfiles (.lando, .env, ...) in the explorer and in file search.
  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        sources = {
          explorer = { hidden = true, ignored = true },
          files = { hidden = true },
        },
      },
    },
  },
  -- Minimal statusline: mode, branch, diagnostics, file name | line:col.
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      local icons = LazyVim.config.icons
      opts.sections.lualine_c = {
        {
          "diagnostics",
          symbols = {
            error = icons.diagnostics.Error,
            warn = icons.diagnostics.Warn,
            info = icons.diagnostics.Info,
            hint = icons.diagnostics.Hint,
          },
        },
        { "filetype", icon_only = true, separator = "", padding = { left = 1, right = 0 } },
        { LazyVim.lualine.pretty_path({ length = 1 }) },
      }
      opts.sections.lualine_x = {
        -- macro recording indicator ("recording @q")
        {
          function() return require("noice").api.status.mode.get() end,
          cond = function() return package.loaded["noice"] and require("noice").api.status.mode.has() end,
          color = function() return { fg = Snacks.util.color("Constant") } end,
        },
      }
      opts.sections.lualine_y = { { "location", padding = { left = 1, right = 1 } } }
      opts.sections.lualine_z = {}
    end,
  },
  -- markdownlint-cli2 on stdin reads config only from nvim's cwd: point it at the global one.
  {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = {
      linters = {
        ["markdownlint-cli2"] = {
          args = { "--config", vim.fn.expand("~/.markdownlint-cli2.jsonc"), "-" },
        },
      },
    },
  },
}
