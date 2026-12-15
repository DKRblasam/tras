return {
  -- Configuración de TypeScript / JavaScript
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        vtsls = {
          settings = {
            javascript = {
              suggest = {
                completeFunctionCalls = true,
              },
              updateImportsOnFileMove = {
                enabled = "always",
              },
              inlayHints = {
                parameterNames = {
                  enabled = "literals",
                },
              },
            },
            typescript = {
              suggest = {
                completeFunctionCalls = true,
              },
            },
          },
        },
      },
    },
  },

  -- Parsers para React Native y Expo
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}

      vim.list_extend(opts.ensure_installed, {
        "javascript",
        "jsdoc",
        "typescript",
        "tsx",
        "json",
        "jsonc",
        "lua",
        "bash",
      })
    end,
  },
}
