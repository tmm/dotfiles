local icons = require("config").icons

return {
  -- amp.nvim (https://github.com/sourcegraph/amp.nvim)
  {
    "sourcegraph/amp.nvim",
    branch = "main",
    lazy = false,
    opts = { auto_start = not vim.g.dotfiles_bootstrap, log_level = "info" },
  },

  -- blink.cmp (https://github.com/saghen/blink.cmp)
  {
    "saghen/blink.cmp",
    event = { "InsertEnter", "CmdlineEnter" },
    version = not vim.g.lazyvim_blink_main and "*",
    build = vim.g.lazyvim_blink_main and "cargo build --release",
    opts_extend = {
      "sources.completion.enabled_providers",
      "sources.compat",
      "sources.default",
    },
    dependencies = {
      "rafamadriz/friendly-snippets",
    },
    opts = {
      appearance = {
        use_nvim_cmp_as_default = false,
        nerd_font_variant = "mono",
      },
      cmdline = {
        enabled = true,
        keymap = {
          preset = "cmdline",
          ["<Right>"] = false,
          ["<Left>"] = false,
        },
        completion = {
          list = { selection = { preselect = false } },
          menu = {
            auto_show = function(_ctx)
              return vim.fn.getcmdtype() == ":"
            end,
          },
          ghost_text = { enabled = true },
        },
      },
      completion = {
        accept = {
          -- experimental auto-brackets support
          auto_brackets = {
            enabled = true,
          },
        },
        documentation = {
          auto_show = true,
          auto_show_delay_ms = 200,
        },
        ghost_text = {
          enabled = vim.g.ai_cmp,
        },
        menu = {
          draw = {
            treesitter = { "lsp" },
          },
        },
      },
      keymap = {
        ["<C-space>"] = { "show", "show_documentation", "hide_documentation" },
        ["<CR>"] = { "accept", "fallback" },
        ["<C-k>"] = { "select_prev", "fallback" },
        ["<C-j>"] = { "select_next", "fallback" },
        ["<C-b>"] = { "scroll_documentation_up", "fallback" },
        ["<C-f>"] = { "scroll_documentation_down", "fallback" },
        ["<Tab>"] = { "snippet_forward", "fallback" },
        ["<S-Tab>"] = { "snippet_backward", "fallback" },
      },
      snippets = {
        preset = "default",
      },
      -- experimental signature help support
      signature = { enabled = true },
      sources = {
        -- adding any nvim-cmp sources here will enable them
        -- with blink.compat
        compat = {},
        default = { "lsp", "path", "snippets", "buffer" },
        providers = {
          snippets = {
            transform_items = function(_, items)
              -- stylua: ignore
              local excluded = {
                  -- react.json
                  "rcc", "rcjc", "rccp", "rcfc",
                  -- react-es7.json (TS)
                  "tsrcc", "tsrce", "tsrpc", "tsrpce", "tsrcredux",
                  -- react-es7.json (JS)
                  "rcredux", "rcreduxp", "rce", "rcep",
                  -- react-es7.json (PureComponent)
                  "rpc", "rpcp", "rpce",
                  -- react-native
                  "rnc", "rnce", "rncs", "rnpc", "rnpce", "rnrc",
                }
              return vim.tbl_filter(function(item)
                return not vim.tbl_contains(excluded, item.label)
              end, items)
            end,
          },
        },
      },
    },
    config = function(_, opts)
      if opts.snippets and opts.snippets.preset == "default" then
        opts.snippets.expand = require("util.cmp").expand
      end

      -- override <Tab> to use custom snippet_forward
      opts.keymap["<Tab>"] = {
        require("util.cmp").map({ "snippet_forward" }),
        "fallback",
      }

      -- setup compat sources
      local enabled = opts.sources.default
      for _, source in ipairs(opts.sources.compat or {}) do
        opts.sources.providers[source] = vim.tbl_deep_extend(
          "force",
          { name = source, module = "blink.compat.source" },
          opts.sources.providers[source] or {}
        )
        if type(enabled) == "table" and not vim.tbl_contains(enabled, source) then
          table.insert(enabled, source)
        end
      end

      -- Unset custom prop to pass blink.cmp validation
      opts.sources.compat = nil

      -- check if we need to override symbol kinds
      for _, provider in pairs(opts.sources.providers or {}) do
        if provider.kind then
          local CompletionItemKind = require("blink.cmp.types").CompletionItemKind
          local kind_idx = #CompletionItemKind + 1

          CompletionItemKind[kind_idx] = provider.kind
          ---@diagnostic disable-next-line: no-unknown
          CompletionItemKind[provider.kind] = kind_idx

          local transform_items = provider.transform_items
          provider.transform_items = function(ctx, items)
            items = transform_items and transform_items(ctx, items) or items
            for _, item in ipairs(items) do
              item.kind = kind_idx or item.kind
              item.kind_icon = icons.kinds[item.kind_name] or item.kind_icon or nil
            end
            return items
          end

          -- Unset custom prop to pass blink.cmp validation
          provider.kind = nil
        end
      end

      opts.appearance.kind_icons = vim.tbl_extend("force", opts.appearance.kind_icons or {}, icons.kinds)

      require("blink.cmp").setup(opts)
    end,
  },

  -- conform.nvim (https://github.com/stevearc/conform.nvim)
  {
    "stevearc/conform.nvim",
    dependencies = { "mason.nvim" },
    lazy = true,
    cmd = "ConformInfo",
    keys = {
      {
        "<leader>cF",
        function()
          require("conform").format({ formatters = { "injected" }, timeout_ms = 3000 })
        end,
        mode = { "n", "x" },
        desc = "Format Injected Langs",
      },
    },
    init = function()
      -- Install the conform formatter on VeryLazy
      require("util.init").on_very_lazy(function()
        require("util.format").register({
          name = "conform.nvim",
          priority = 100,
          primary = true,
          format = function(buf)
            require("conform").format({ bufnr = buf })
          end,
          sources = function(buf)
            local ret = require("conform").list_formatters(buf)
            return vim.tbl_map(function(v)
              return v.name
            end, ret)
          end,
        })
      end)
    end,
    opts = function()
      local format_util = require("util.format")

      local function find_node_binary(bin, ctx)
        return vim.fs.find("node_modules/.bin/" .. bin, { path = ctx.filename, upward = true })[1]
      end

      local function find_root(config_files, ctx)
        local config = vim.fs.find(config_files, { path = ctx.filename, upward = true })[1]
        return config and vim.fs.dirname(config) or nil
      end

      local function get_oxfmt_command(ctx)
        return find_node_binary("vp", ctx) or find_node_binary("oxfmt", ctx)
      end

      local opts = {
        default_format_opts = {
          timeout_ms = 3000,
          async = false, -- not recommended to change
          quiet = false, -- not recommended to change
          lsp_format = "fallback", -- not recommended to change
        },
        formatters_by_ft = {
          css = { "oxfmt", "biome-check", stop_after_first = true },
          eex = { "mix" },
          elixir = { "mix" },
          fish = { "fish_indent" },
          heex = { "mix" },
          json = { "oxfmt", "biome-check", stop_after_first = true },
          jsonc = { "oxfmt", "biome-check", stop_after_first = true },
          lua = { "stylua" },
          nix = { "nixfmt" },
          sh = { "shfmt" },
          svelte = { "oxfmt", "biome-check", stop_after_first = true },
          swift = { "swift" },
          typescript = { "oxfmt", "biome-check", stop_after_first = true },
          typescriptreact = { "oxfmt", "biome-check", stop_after_first = true },
          vue = { "oxfmt", "biome-check", stop_after_first = true },
        },
        formatters = {
          injected = { options = { ignore_errors = true } },
          ["biome-check"] = {
            command = function(self, ctx)
              return vim.fs.find("node_modules/.bin/biome", { path = ctx.filename, upward = true })[1] or "biome"
            end,
            condition = function(self, ctx)
              return vim.fs.find("node_modules/.bin/biome", { path = ctx.filename, upward = true })[1] ~= nil
            end,
          },
          oxfmt = {
            command = function(self, ctx)
              return get_oxfmt_command(ctx) or "oxfmt"
            end,
            args = function(self, ctx)
              if vim.fs.basename(get_oxfmt_command(ctx) or "") == "vp" then
                return { "fmt", "--stdin-filepath", "$FILENAME" }
              end
              return { "--stdin-filepath", "$FILENAME" }
            end,
            stdin = true,
            cwd = function(self, ctx)
              if vim.fs.basename(get_oxfmt_command(ctx) or "") == "vp" then
                return find_root(format_util.vite_config_files, ctx) or find_root({ "package.json" }, ctx)
              end
              return find_root(format_util.oxfmt_config_files, ctx)
            end,
            condition = function(self, ctx)
              local command = get_oxfmt_command(ctx)
              if command == nil then
                return false
              end
              if vim.fs.basename(command) == "vp" then
                return #vim.lsp.get_clients({ bufnr = ctx.buf, name = "oxfmt" }) == 0
              end
              return true
            end,
          },
        },
      }
      return opts
    end,
  },

  -- gitsigns.nvim (https://github.com/lewis6991/gitsigns.nvim)
  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      current_line_blame_opts = { delay = 500 },
      on_attach = function(buffer)
        local gs = package.loaded.gitsigns

        local function map(mode, l, r, desc)
          vim.keymap.set(mode, l, r, { buffer = buffer, desc = desc, silent = true })
        end

        -- stylua: ignore start
        map("n", "]h", function()
          if vim.wo.diff then
            vim.cmd.normal({ "]c", bang = true })
          else
            gs.nav_hunk("next")
          end
        end, "Next Hunk")
        map("n", "[h", function()
          if vim.wo.diff then
            vim.cmd.normal({ "[c", bang = true })
          else
            gs.nav_hunk("prev")
          end
        end, "Prev Hunk")
        map("n", "]H", function() gs.nav_hunk("last") end, "Last Hunk")
        map("n", "[H", function() gs.nav_hunk("first") end, "First Hunk")
        map({ "n", "x" }, "<leader>ghs", ":Gitsigns stage_hunk<CR>", "Stage Hunk")
        map({ "n", "x" }, "<leader>ghr", ":Gitsigns reset_hunk<CR>", "Reset Hunk")
        map("n", "<leader>ghS", gs.stage_buffer, "Stage Buffer")
        map("n", "<leader>ghu", gs.undo_stage_hunk, "Undo Stage Hunk")
        map("n", "<leader>ghR", gs.reset_buffer, "Reset Buffer")
        map("n", "<leader>ghp", gs.preview_hunk_inline, "Preview Hunk Inline")
        map("n", "<leader>ghb", function() gs.blame_line({ full = true }) end, "Blame Line")
        map("n", "<leader>ghB", function() gs.blame() end, "Blame Buffer")
        map("n", "<leader>ghd", gs.diffthis, "Diff This")
        map("n", "<leader>ghD", function() gs.diffthis("~") end, "Diff This ~")
        map({ "o", "x" }, "ih", ":<C-U>Gitsigns select_hunk<CR>", "GitSigns Select Hunk")
      end,
      signs = {
        add = { text = "▎" },
        change = { text = "▎" },
        changedelete = { text = "▎" },
        delete = { text = "" },
        topdelete = { text = "" },
        untracked = { text = "▎" },
      },
      signs_staged = {
        add = { text = "▎" },
        change = { text = "▎" },
        changedelete = { text = "▎" },
        delete = { text = "" },
        topdelete = { text = "" },
      },
    },
  },

  -- flash.nvim (https://github.com/folke/flash.nvim)
  {
    "folke/flash.nvim",
    event = "VeryLazy",
    opts = {},
    -- stylua: ignore
		keys = {
      { "s", mode = { "n", "x", "o" }, function() require("flash").jump() end, desc = "Flash" },
      { "S", mode = { "n", "o", "x" }, function() require("flash").treesitter() end, desc = "Flash Treesitter" },
      { "r", mode = "o", function() require("flash").remote() end, desc = "Remote Flash" },
      { "R", mode = { "o", "x" }, function() require("flash").treesitter_search() end, desc = "Treesitter Search" },
      { "<c-s>", mode = { "c" }, function() require("flash").toggle() end, desc = "Toggle Flash Search" },
      -- Simulate nvim-treesitter incremental selection
      { "<c-space>", mode = { "n", "o", "x" },
        function()
          require("flash").treesitter({
            actions = {
              ["<c-space>"] = "next",
              ["<BS>"] = "prev"
            }
          })
        end, desc = "Treesitter Incremental Selection" },
    },
  },

  -- grug-far.nvim (https://github.com/MagicDuck/grug-far.nvim)
  {
    "MagicDuck/grug-far.nvim",
    opts = { headerMaxWidth = 80 },
    cmd = { "GrugFar", "GrugFarWithin" },
    keys = {
      {
        "<leader>sr",
        function()
          local grug = require("grug-far")
          local ext = vim.bo.buftype == "" and vim.fn.expand("%:e")
          grug.open({
            transient = true,
            prefills = {
              filesFilter = ext and ext ~= "" and "*." .. ext or nil,
            },
          })
        end,
        mode = { "n", "x" },
        desc = "Search and Replace",
      },
    },
    config = function(_, opts)
      require("grug-far").setup(opts)

      -- add highlight group for grug-far
      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("grug_far_hl", { clear = true }),
        pattern = { "grug-far" },
        callback = function()
          vim.wo.winhighlight = "Normal:GrugFarNormal"
        end,
      })
    end,
  },

  -- lualine.nvim (https://github.com/nvim-lualine/lualine.nvim)
  {
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    init = function()
      vim.g.lualine_laststatus = vim.o.laststatus
      if vim.fn.argc(-1) > 0 then
        -- set an empty statusline till lualine loads
        vim.o.statusline = " "
      else
        -- hide the statusline on the starter page
        vim.o.laststatus = 0
      end
    end,
    config = function()
      local conditions = {
        buffer_not_empty = function()
          return vim.fn.empty(vim.fn.expand("%:t")) ~= 1
        end,
      }

      local function msg_area_theme()
        local hl = vim.api.nvim_get_hl(0, { name = "MsgArea" })
        local c = {
          bg = hl.bg and string.format("#%06x", hl.bg),
          fg = hl.fg and string.format("#%06x", hl.fg),
        }
        return {
          normal = { c = c },
          insert = { c = c },
          visual = { c = c },
          replace = { c = c },
          command = { c = c },
          inactive = { c = c },
        }
      end

      vim.api.nvim_create_autocmd("ColorScheme", {
        callback = function()
          local ok, lualine = pcall(require, "lualine")
          if ok then
            lualine.setup({ options = { theme = msg_area_theme() } })
          end
        end,
      })

      require("lualine").setup({
        extensions = { "lazy", "fzf" },
        options = {
          always_divide_middle = true,
          component_separators = "",
          disabled_filetypes = {
            "gitsigns-blame",
          },
          globalstatus = false,
          icons_enabled = true,
          section_separators = "",
          theme = msg_area_theme(),
        },
        sections = {
          lualine_a = {},
          lualine_b = {},
          lualine_c = {
            { "mode", color = "MsgArea" },
            {
              "filename",
              color = "MsgArea",
              cond = conditions.buffer_not_empty,
              symbols = { modified = "", readonly = "", unnamed = "" },
            },
            { "branch", color = "MsgArea", icon = icons.git.Branch },
            {
              "diff",
              color = "MsgArea",
              symbols = {
                added = icons.git.Added,
                modified = icons.git.Modified,
                removed = icons.git.Removed,
              },
              source = function()
                local gitsigns = vim.b.gitsigns_status_dict
                if gitsigns then
                  return {
                    added = gitsigns.added,
                    modified = gitsigns.changed,
                    removed = gitsigns.removed,
                  }
                end
              end,
            },
          },
          lualine_x = {
            {
              "diagnostics",
              color = "MsgArea",
              sources = { "nvim_diagnostic" },
              symbols = {
                error = icons.diagnostics.Error,
                hint = icons.diagnostics.Hint,
                info = icons.diagnostics.Info,
                warn = icons.diagnostics.Warn,
              },
            },
            {
              require("noice").api.status.search.get,
              cond = require("noice").api.status.search.has,
              color = "MsgArea",
            },
            -- stylua: ignore
            { require("lazy.status").updates, cond = require("lazy.status").has_updates, color = "MsgArea" },
            { "progress", color = "MsgArea" },
            { "location", color = "MsgArea" },
          },
          lualine_y = {},
          lualine_z = {},
        },
        inactive_sections = {
          lualine_a = {},
          lualine_b = {},
          lualine_c = {
            { "filename", color = "StatusLine" },
          },
          lualine_x = {},
          lualine_y = {},
          lualine_z = {},
        },
        tabline = {},
      })
    end,
  },

  -- mason.nvim (https://github.com/mason-org/mason.nvim)
  {
    "mason-org/mason.nvim",
    cmd = "Mason",
    keys = {
      { "<leader>cm", "<cmd>Mason<cr>", desc = "Mason" },
    },
    build = ":MasonUpdate",
    opts_extend = { "ensure_installed" },
    opts = {
      ensure_installed = {
        "biome",
        "shfmt",
        "stylua",
        "svelte-language-server",
        "tailwindcss-language-server",
        "vue-language-server",
      },
    },
    config = function(_, opts)
      require("mason").setup(opts)
      if vim.g.dotfiles_bootstrap then
        return
      end
      local mr = require("mason-registry")

      mr:on("package:install:success", function()
        vim.defer_fn(function()
          -- trigger FileType event to possibly load this newly installed LSP server
          require("lazy.core.handler.event").trigger({
            event = "FileType",
            buf = vim.api.nvim_get_current_buf(),
          })
        end, 100)
      end)

      mr.refresh(function()
        for _, tool in ipairs(opts.ensure_installed) do
          local p = mr.get_package(tool)
          if not p:is_installed() then
            p:install()
          end
        end
      end)
    end,
  },

  -- mini.nvim (https://github.com/nvim-mini/mini.nvim)
  {
    "nvim-mini/mini.icons",
    event = "VeryLazy",
    init = function()
      package.preload["nvim-web-devicons"] = function()
        require("mini.icons").mock_nvim_web_devicons()
        return package.loaded["nvim-web-devicons"]
      end
    end,
  },
  {
    "nvim-mini/mini.pairs",
    event = "VeryLazy",
    opts = {
      modes = { insert = true, command = true, terminal = false },
      -- skip autopair when next character is one of these
      skip_next = [=[[%w%%%'%[%\"%.%`%$]]=],
      -- skip autopair when the cursor is inside these treesitter nodes
      skip_ts = { "string" },
      -- skip autopair when next character is closing pair
      -- and there are more closing pairs than opening pairs
      skip_unbalanced = true,
      -- better deal with markdown code blocks
      markdown = true,
    },
    config = function(_, opts)
      require("util.mini").pairs(opts)
    end,
  },
  {
    "nvim-mini/mini.surround",
    event = "VeryLazy",
    opts = {
      mappings = {
        add = "gsa", -- Add surrounding in Normal and Visual modes
        delete = "gsd", -- Delete surrounding
        find = "gsf", -- Find surrounding (to the right)
        find_left = "gsF", -- Find surrounding (to the left)
        highlight = "gsh", -- Highlight surrounding
        replace = "gsr", -- Replace surrounding
      },
    },
  },

  -- noice.nvim (https://github.com/folke/noice.nvim)
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    dependencies = {
      "MunifTanjim/nui.nvim",
    },
    -- stylua: ignore
    keys = {
      { "<leader>sn", "", desc = "+noice"},
      { "<S-Enter>", function() require("noice").redirect(vim.fn.getcmdline()) end, mode = "c", desc = "Redirect Cmdline" },
      { "<leader>snl", function() require("noice").cmd("last") end, desc = "Noice Last Message" },
      { "<leader>snh", function() require("noice").cmd("history") end, desc = "Noice History" },
      { "<leader>sna", function() require("noice").cmd("all") end, desc = "Noice All" },
      { "<leader>snt", function() require("noice").cmd("pick") end, desc = "Noice Picker (FzfLua)" },
      { "<c-f>", function() if not require("noice.lsp").scroll(4) then return "<c-f>" end end, silent = true, expr = true, desc = "Scroll Forward", mode = {"i", "n", "s"} },
      { "<c-b>", function() if not require("noice.lsp").scroll(-4) then return "<c-b>" end end, silent = true, expr = true, desc = "Scroll Backward", mode = {"i", "n", "s"}},
    },
    opts = {
      cmdline = {
        format = {
          cmdline = { icon = icons.misc.PromptPrefix },
          search_down = { icon = " " },
          search_up = { icon = " " },
        },
      },
      lsp = {
        hover = {
          silent = true, -- suppress "No information available" when multiple LSP clients are attached
        },
        -- override markdown rendering so plugins use **Treesitter**
        override = {
          ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
          ["vim.lsp.util.stylize_markdown"] = true,
        },
      },
      presets = {
        bottom_search = true,
        command_palette = true,
        long_message_to_split = true,
        lsp_doc_border = false,
      },
      routes = {
        {
          filter = {
            event = "msg_show",
            any = {
              { find = "%d+L, %d+B" },
              { find = "; after #%d+" },
              { find = "; before #%d+" },
              { find = "%d fewer lines" },
              { find = "%d more lines" },
            },
          },
          view = "mini",
          opts = { skip = true },
        },
      },
    },
    config = function(_, opts)
      -- HACK: noice shows messages from before it was enabled,
      -- but this is not ideal when Lazy is installing plugins,
      -- so clear the messages in this case.
      if vim.o.filetype == "lazy" then
        vim.cmd([[messages clear]])
      end
      require("noice").setup(opts)
    end,
  },

  -- nvim-lspconfig (https://github.com/neovim/nvim-lspconfig)
  {
    "neovim/nvim-lspconfig",
    event = { "BufReadPre", "BufNewFile", "BufWritePre" },
    dependencies = {
      "mason.nvim",
      { "mason-org/mason-lspconfig.nvim", config = function() end },
    },
    opts_extend = { "servers.*.keys" },
    opts = function()
      local format_util = require("util.format")
      local ret = {
        diagnostics = {
          underline = true,
          update_in_insert = false,
          virtual_text = {
            spacing = 4,
            source = "if_many",
            prefix = "●",
            -- this will set set the prefix to a function that returns the diagnostics icon based on the severity
            -- prefix = "icons",
          },
          severity_sort = true,
          signs = {
            text = {
              [vim.diagnostic.severity.ERROR] = icons.diagnostics.Error,
              [vim.diagnostic.severity.HINT] = icons.diagnostics.Hint,
              [vim.diagnostic.severity.INFO] = icons.diagnostics.Info,
              [vim.diagnostic.severity.WARN] = icons.diagnostics.Warn,
            },
          },
        },
        -- Enable this to enable the builtin LSP inlay hints on Neovim.
        -- Be aware that you also will need to properly configure your LSP server to
        -- provide the inlay hints.
        inlay_hints = {
          enabled = false,
          exclude = { "vue" }, -- filetypes for which you don't want to enable inlay hints
        },
        -- Enable this to enable the builtin LSP code lenses on Neovim.
        -- Be aware that you also will need to properly configure your LSP server to
        -- provide the code lenses.
        codelens = {
          enabled = false,
        },
        -- Enable this to enable the builtin LSP folding on Neovim.
        -- Be aware that you also will need to properly configure your LSP server to
        -- provide the folds.
        folds = {
          enabled = true,
        },
        -- options for vim.lsp.buf.format
        -- `bufnr` and `filter` is handled by the LazyVim formatter,
        -- but can be also overridden when specified
        format = {
          formatting_options = nil,
          timeout_ms = nil,
        },
        -- LSP Server Settings
        -- Sets the default configuration for an LSP client (or all clients if the special name "*" is used).
        servers = {
          -- configuration for all lsp servers
          ["*"] = {
            capabilities = {
              workspace = {
                fileOperations = {
                  didRename = true,
                  willRename = true,
                },
              },
            },
            -- stylua: ignore
            keys = {
              { "<leader>cl", "<cmd>LspInfo<cr>", desc = "Lsp Info" },
              { "gd", function() require("snacks").picker.lsp_definitions() end, desc = "Goto Definition", has = "definition" },
              { "gr", function() require("snacks").picker.lsp_references() end, nowait = true, desc = "References" },
              { "gI", function() require("snacks").picker.lsp_implementations() end, desc = "Goto Implementation" },
              { "gy", function() require("snacks").picker.lsp_type_definitions() end, desc = "Goto T[y]pe Definition" },
              { "gD", vim.lsp.buf.declaration, desc = "Goto Declaration" },
              { "<leader>ss", function() require("snacks").picker.lsp_symbols({ filter = require("config").kind_filter }) end, desc = "LSP Symbols", has = "documentSymbol" },
              { "<leader>sS", function() require("snacks").picker.lsp_workspace_symbols({ filter = require("config").kind_filter }) end, desc = "LSP Workspace Symbols", has = "workspace/symbols" },
              { "\\", function() return vim.lsp.buf.hover() end, desc = "Hover" },
              { "gK", function() return vim.lsp.buf.signature_help() end, desc = "Signature Help", has = "signatureHelp" },
              { "<c-k>", function() vim.lsp.buf.signature_help() end, mode = "i", desc = "Signature Help", has = "signatureHelp" },
              { "<leader>ca", vim.lsp.buf.code_action, desc = "Code Action", mode = { "n", "x" }, has = "codeAction" },
              { "<leader>cc", vim.lsp.codelens.run, desc = "Run Codelens", mode = { "n", "x" }, has = "codeLens" },
              { "<leader>cC", vim.lsp.codelens.refresh, desc = "Refresh & Display Codelens", mode = { "n" }, has = "codeLens" },
              { "<leader>cR", function() require("snacks").rename.rename_file() end, desc = "Rename File", mode ={"n"}, has = { "workspace/didRenameFiles", "workspace/willRenameFiles" } },
              { "<leader>cr", vim.lsp.buf.rename, desc = "Rename", has = "rename" },
              { "<leader>cA", require("util.lsp").action.source, desc = "Source Action", has = "codeAction" },
              { "<leader>co", require("util.lsp").action["source.organizeImports"], desc = "Organize Imports", has = "codeAction",
                enabled = function(buf)
                  local code_actions = vim.tbl_filter(function(action)
                    return action:find("^source%.organizeImports%.?")
                  end, require("util.lsp").code_actions({ bufnr = buf }))
                  return #code_actions > 0
                end },
              { "]]", function() require("snacks").words.jump(vim.v.count1) end, has = "documentHighlight",
                desc = "Next Reference", enabled = function() return require("snacks").words.is_enabled() end },
              { "[[", function() require("snacks").words.jump(-vim.v.count1) end, has = "documentHighlight",
                desc = "Prev Reference", enabled = function() return require("snacks").words.is_enabled() end },
              { "<a-n>", function() require("snacks").words.jump(vim.v.count1, true) end, has = "documentHighlight",
                desc = "Next Reference", enabled = function() return require("snacks").words.is_enabled() end },
              { "<a-p>", function() require("snacks").words.jump(-vim.v.count1, true) end, has = "documentHighlight",
                desc = "Prev Reference", enabled = function() return require("snacks").words.is_enabled() end },
            },
          },
          stylua = { enabled = false },
          biome = {
            settings = {},
          },
          sourcekit = {
            enabled = vim.fn.has("macunix") == 1,
            mason = false,
            cmd = { "xcrun", "sourcekit-lsp" },
          },
          oxfmt = {
            mason = false,
            cmd = function(dispatchers, config)
              local cmd = (config or {}).root_dir and config.root_dir .. "/node_modules/.bin/oxfmt"
              if cmd and vim.fn.executable(cmd) == 1 then
                return vim.lsp.rpc.start({ cmd, "--lsp" }, dispatchers, { env = { VP_COMMAND = "fmt" } })
              end
            end,
            root_dir = function(bufnr, on_dir)
              local fname = vim.api.nvim_buf_get_name(bufnr)
              local root_file = vim.fs.find(format_util.oxfmt_root_files, { path = fname, upward = true })[1]
              local root = root_file and vim.fs.dirname(root_file) or nil
              if root and vim.fn.executable(root .. "/node_modules/.bin/oxfmt") == 1 then
                on_dir(root)
              end
            end,
          },
          oxlint = {
            root_dir = function(bufnr, on_dir)
              -- prefer the top-level oxlint config if it exists (monorepo support)
              local git = vim.fs.root(bufnr, ".git")
              local markers = { ".oxlintrc.json", ".oxlintrc.jsonc", "oxlint.config.ts", "vite.config.ts" }
              local root = git and vim.fs.root(git, markers) or vim.fs.root(bufnr, markers)
              if root then
                on_dir(root)
              end
            end,
            settings = {
              fixKind = "all",
            },
          },
          elixirls = {
            keys = {
              {
                "<leader>cp",
                function()
                  local client = vim.lsp.get_clients({ bufnr = 0, name = "elixirls" })[1]
                  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
                  require("util.lsp").execute({
                    filter = "elixirls",
                    command = "manipulatePipes:serverid",
                    arguments = { "toPipe", params.textDocument.uri, params.position.line, params.position.character },
                  })
                end,
                desc = "To Pipe",
              },
              {
                "<leader>cP",
                function()
                  local client = vim.lsp.get_clients({ bufnr = 0, name = "elixirls" })[1]
                  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
                  require("util.lsp").execute({
                    filter = "elixirls",
                    command = "manipulatePipes:serverid",
                    arguments = { "fromPipe", params.textDocument.uri, params.position.line, params.position.character },
                  })
                end,
                desc = "From Pipe",
              },
            },
            settings = {
              elixirLS = {
                fetchDeps = false,
              },
            },
          },
          lua_ls = {
            -- mason = false, -- set to false if you don't want this server to be installed with mason
            -- Use this to add any additional keymaps
            -- for specific lsp servers
            -- keys = {},
            settings = {
              Lua = {
                diagnostics = {
                  globals = {
                    "after_each",
                    "assert",
                    "before_each",
                    "describe",
                    "it",
                    "require",
                    "use",
                    "vim",
                  },
                },
                workspace = {
                  checkThirdParty = false,
                },
                codeLens = {
                  enable = true,
                },
                completion = {
                  callSnippet = "Replace",
                },
                doc = {
                  privateName = { "^_" },
                },
                hint = {
                  enable = true,
                  setType = false,
                  paramType = true,
                  paramName = "Disable",
                  semicolon = "Disable",
                  arrayIndex = "Disable",
                },
              },
            },
          },
          nil_ls = { mason = vim.fn.executable("nil") == 0 },
          volar = { enabled = false },
          tailwindcss = {
            filetypes_exclude = { "markdown" },
            filetypes_include = {},
            -- additional settings for the server, e.g:
            -- tailwindCSS = { includeLanguages = { someLang = "html" } }
            -- can be addeded to the settings table and will be merged with
            -- this defaults for Phoenix projects
            settings = {
              tailwindCSS = {
                includeLanguages = {
                  elixir = "html-eex",
                  eelixir = "html-eex",
                  heex = "html-eex",
                },
              },
            },
          },
          vue_ls = {
            init_options = {
              vue = {
                hybridMode = true,
              },
            },
          },
          vtsls = {
            filetypes = {
              "javascript",
              "javascriptreact",
              "javascript.jsx",
              "svelte",
              "typescript",
              "typescriptreact",
              "typescript.tsx",
              "vue",
            },
            init_options = {},
            settings = {
              complete_function_calls = true,
              vtsls = {
                enableMoveToFileCodeAction = true,
                autoUseWorkspaceTsdk = true,
                experimental = {
                  completion = {
                    enableServerSideFuzzyMatch = true,
                  },
                },
                tsserver = {
                  globalPlugins = {
                    {
                      name = "@vue/typescript-plugin",
                      location = require("util.init").get_pkg_path(
                        "vue-language-server",
                        "/node_modules/@vue/language-server"
                      ),
                      languages = { "vue" },
                      configNamespace = "typescript",
                      enableForWorkspaceTypeScriptVersions = true,
                    },
                    {
                      name = "typescript-svelte-plugin",
                      location = require("util.init").get_pkg_path(
                        "svelte-language-server",
                        "/node_modules/typescript-svelte-plugin"
                      ),
                      languages = { "svelte" },
                      enableForWorkspaceTypeScriptVersions = true,
                    },
                  },
                },
              },
              typescript = {
                updateImportsOnFileMove = { enabled = "always" },
                suggest = {
                  completeFunctionCalls = true,
                },
                inlayHints = {
                  enumMemberValues = { enabled = true },
                  functionLikeReturnTypes = { enabled = true },
                  parameterNames = { enabled = "literals" },
                  parameterTypes = { enabled = true },
                  propertyDeclarationTypes = { enabled = true },
                  variableTypes = { enabled = false },
                },
              },
            },
            keys = {
              {
                "gD",
                function()
                  local win = vim.api.nvim_get_current_win()
                  local params = vim.lsp.util.make_position_params(win, "utf-16")
                  require("util.lsp").execute({
                    command = "typescript.goToSourceDefinition",
                    arguments = { params.textDocument.uri, params.position },
                    open = true,
                  })
                end,
                desc = "Goto Source Definition",
              },
              {
                "gR",
                function()
                  require("util.lsp").execute({
                    command = "typescript.findAllFileReferences",
                    arguments = { require("util.init").uri.from_buf(0) },
                    open = true,
                  })
                end,
                desc = "File References",
              },
              -- stylua: ignore
              { "<leader>cM", require("util.lsp").action["source.addMissingImports.ts"], desc = "Add missing imports" },
              { "<leader>cu", require("util.lsp").action["source.removeUnused.ts"], desc = "Remove unused imports" },
              { "<leader>cD", require("util.lsp").action["source.fixAll.ts"], desc = "Fix all diagnostics" },
              {
                "<leader>cV",
                function()
                  require("util.lsp").execute({
                    title = "Select TypeScript Version",
                    filter = "vtsls",
                    command = "typescript.selectTypeScriptVersion",
                  })
                end,
                desc = "Select TS workspace version",
              },
              { "<C-\\>", "<cmd>TwoslashQueriesInspect<CR>", desc = "Twoslash Inspect" },
            },
          },
        },
        -- you can do any additional lsp server setup here
        -- return true if you don't want this server to be setup with lspconfig
        setup = {
          -- example to setup with typescript.nvim
          -- ts_ls = function(_, opts)
          --   require("typescript").setup({ server = opts })
          --   return true
          -- end,
          -- Specify * to use this function as a fallback for any server
          -- ["*"] = function(server, opts) end,
          tailwindcss = function(_, opts)
            opts.filetypes = opts.filetypes or {}

            -- Add default filetypes
            vim.list_extend(opts.filetypes, vim.lsp.config.tailwindcss.filetypes)

            -- Remove excluded filetypes
            --- @param ft string
            opts.filetypes = vim.tbl_filter(function(ft)
              return not vim.tbl_contains(opts.filetypes_exclude or {}, ft)
            end, opts.filetypes)

            -- Add additional filetypes
            vim.list_extend(opts.filetypes, opts.filetypes_include or {})
          end,
          vtsls = function(_, opts)
            local function workspace_tsdk(root_dir)
              if not root_dir then
                return nil
              end

              local tsdk = root_dir .. "/node_modules/typescript/lib"
              if
                vim.uv.fs_stat(tsdk .. "/tsserverlibrary.js")
                or vim.uv.fs_stat(tsdk .. "/typescript.js")
                or vim.uv.fs_stat(tsdk .. "/tsserver.js")
              then
                return tsdk
              end
            end

            local before_init = opts.before_init
            opts.before_init = function(params, config)
              local tsdk = workspace_tsdk(config.root_dir)
              if tsdk then
                config.settings = config.settings or {}
                config.settings.typescript = config.settings.typescript or {}
                config.settings.typescript.tsdk = tsdk
              end

              if before_init then
                before_init(params, config)
              end
            end

            require("snacks").util.lsp.on({ name = "vtsls" }, function(_buffer, client)
              client.commands["_typescript.moveToFileRefactoring"] = function(command, _ctx)
                ---@diagnostic disable-next-line: deprecated
                local action, uri, range = unpack(command.arguments)

                local function move(newf)
                  client:request("workspace/executeCommand", {
                    command = command.command,
                    arguments = { action, uri, range, newf },
                  })
                end

                local fname = require("util.init").uri.to_fname(uri)
                client:request("workspace/executeCommand", {
                  command = "typescript.tsserverRequest",
                  arguments = {
                    "getMoveToRefactoringFileSuggestions",
                    {
                      file = fname,
                      startLine = range.start.line + 1,
                      startOffset = range.start.character + 1,
                      endLine = range["end"].line + 1,
                      endOffset = range["end"].character + 1,
                    },
                  },
                }, function(_, result)
                  ---@type string[]
                  local files = result.body.files
                  table.insert(files, 1, "Enter new path...")
                  vim.ui.select(files, {
                    prompt = "Select move destination:",
                    format_item = function(f)
                      return vim.fn.fnamemodify(f, ":~:.")
                    end,
                  }, function(f)
                    if f and f:find("^Enter new path") then
                      vim.ui.input({
                        prompt = "Enter move destination:",
                        default = vim.fn.fnamemodify(fname, ":h") .. "/",
                        completion = "file",
                      }, function(newf)
                        return newf and move(newf)
                      end)
                    elseif f then
                      move(f)
                    end
                  end)
                end)
              end
            end)
            -- copy typescript settings to javascript
            opts.settings.javascript =
              vim.tbl_deep_extend("force", {}, opts.settings.typescript, opts.settings.javascript or {})
          end,
        },
      }
      return ret
    end,
    config = vim.schedule_wrap(function(_, opts)
      -- setup autoformat
      require("util.format").register(require("util.lsp").formatter({
        name = "oxfmt LSP",
        filter = "oxfmt",
        priority = 50,
      }))
      require("util.format").register(require("util.lsp").formatter())

      -- setup keymaps
      local names = vim.tbl_keys(opts.servers) ---@type string[]
      table.sort(names)
      for _, server in ipairs(names) do
        local server_opts = opts.servers[server]
        if type(server_opts) == "table" and server_opts.keys then
          require("util.keymaps").set({ name = server ~= "*" and server or nil }, server_opts.keys)
        end
      end

      -- diagnostics signs
      if vim.fn.has("nvim-0.10.0") == 0 then
        if type(opts.diagnostics.signs) ~= "boolean" then
          for severity, icon in pairs(opts.diagnostics.signs.text) do
            local name = vim.diagnostic.severity[severity]:lower():gsub("^%l", string.upper)
            name = "DiagnosticSign" .. name
            vim.fn.sign_define(name, { text = icon, texthl = name, numhl = "" })
          end
        end
      end

      -- inlay hints
      if opts.inlay_hints.enabled then
        require("snacks").util.lsp.on({ method = "textDocument/inlayHint" }, function(buffer)
          if
            vim.api.nvim_buf_is_valid(buffer)
            and vim.bo[buffer].buftype == ""
            and not vim.tbl_contains(opts.inlay_hints.exclude, vim.bo[buffer].filetype)
          then
            vim.lsp.inlay_hint.enable(true, { bufnr = buffer })
          end
        end)
      end

      -- folds
      if opts.folds.enabled then
        require("snacks").util.lsp.on({ method = "textDocument/foldingRange" }, function()
          if require("util.init").set_default("foldmethod", "expr") then
            require("util.init").set_default("foldexpr", "v:lua.vim.lsp.foldexpr()")
          end
        end)
      end

      -- code lens
      if opts.codelens.enabled and vim.lsp.codelens then
        require("snacks").util.lsp.on({ method = "textDocument/codeLens" }, function(buffer)
          vim.lsp.codelens.refresh()
          vim.api.nvim_create_autocmd({ "BufEnter", "CursorHold", "InsertLeave" }, {
            buffer = buffer,
            callback = vim.lsp.codelens.refresh,
          })
        end)
      end

      if type(opts.diagnostics.virtual_text) == "table" and opts.diagnostics.virtual_text.prefix == "icons" then
        opts.diagnostics.virtual_text.prefix = function(diagnostic)
          for d, icon in pairs(icons.diagnostics) do
            if diagnostic.severity == vim.diagnostic.severity[d:upper()] then
              return icon
            end
          end
          return "●"
        end
      end
      vim.diagnostic.config(vim.deepcopy(opts.diagnostics))

      if opts.capabilities then
        require("util.init").warn(
          "lsp-config.opts.capabilities is deprecated. Use lsp-config.opts.servers['*'].capabilities instead"
        )
        opts.servers["*"] = vim.tbl_deep_extend("force", opts.servers["*"] or {}, {
          capabilities = opts.capabilities,
        })
      end

      if opts.servers["*"] then
        vim.lsp.config("*", opts.servers["*"])
      end

      -- get all the servers that are available through mason-lspconfig
      local have_mason = require("util.init").has("mason-lspconfig.nvim")
      local mason_all = have_mason
          and vim.tbl_keys(require("mason-lspconfig.mappings").get_mason_map().lspconfig_to_package)
        or {}
      local mason_exclude = {} ---@type string[]

      ---@return boolean? exclude automatic setup
      local function configure(server)
        if server == "*" then
          return false
        end
        local sopts = opts.servers[server]
        sopts = sopts == true and {} or (not sopts) and { enabled = false } or sopts

        if sopts.enabled == false then
          mason_exclude[#mason_exclude + 1] = server
          return
        end

        local use_mason = sopts.mason ~= false and vim.tbl_contains(mason_all, server)
        local setup = opts.setup[server] or opts.setup["*"]
        if setup and setup(server, sopts) then
          mason_exclude[#mason_exclude + 1] = server
        else
          vim.lsp.config(server, sopts) -- configure the server
          if not use_mason then
            vim.lsp.enable(server)
          end
        end
        return use_mason
      end

      local install = vim.tbl_filter(configure, vim.tbl_keys(opts.servers))
      if have_mason then
        require("mason-lspconfig").setup({
          ensure_installed = vim.list_extend(
            install,
            require("util.init").opts("mason-lspconfig.nvim").ensure_installed or {}
          ),
          automatic_enable = { exclude = mason_exclude },
        })
      end
    end),
  },

  -- nvim-treesitter (https://github.com/nvim-treesitter/nvim-treesitter)
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    version = false,
    build = function()
      if vim.g.dotfiles_bootstrap then
        return
      end
      local TS = require("nvim-treesitter")
      if not TS.get_installed then
        require("util.init").error(
          "Please restart Neovim and run `:TSUpdate` to use the `nvim-treesitter` **main** branch."
        )
        return
      end
      -- make sure we're using the latest treesitter util
      package.loaded["util.treesitter"] = nil
      require("util.treesitter").build(function()
        TS.update(nil, { summary = true })
      end)
    end,
    event = { "VeryLazy" },
    lazy = vim.fn.argc(-1) == 0,
    cmd = { "TSUpdate", "TSInstall", "TSLog", "TSUninstall" },
    opts_extend = { "ensure_installed" },
    opts = {
      indent = { enable = true },
      highlight = { enable = true },
      folds = { enable = true },
      ensure_installed = {
        "bash",
        "c",
        "css",
        "diff",
        "elixir",
        "eex",
        "fish",
        "gitignore",
        "heex",
        "html",
        "javascript",
        "jsdoc",
        "json",
        "lua",
        "luadoc",
        "luap",
        "markdown",
        "markdown_inline",
        "nix",
        "printf",
        "query",
        "regex",
        "ron",
        "rust",
        "svelte",
        "swift",
        "toml",
        "tsx",
        "typescript",
        "vim",
        "vimdoc",
        "vue",
        "xml",
        "yaml",
      },
    },
    config = function(_, opts)
      local TS = require("nvim-treesitter")

      vim.treesitter.language.register("json", "jsonc")

      setmetatable(require("nvim-treesitter.install"), {
        __newindex = function(_, k)
          if k == "compilers" then
            vim.schedule(function()
              require("util.init").error({
                "Setting custom compilers for `nvim-treesitter` is no longer supported.",
                "",
                "For more info, see:",
                "- [compilers](https://docs.rs/cc/latest/cc/#compile-time-requirements)",
              })
            end)
          end
        end,
      })

      -- some quick sanity checks
      if not TS.get_installed then
        return require("util.init").error("Please use `:Lazy` and update `nvim-treesitter`")
      elseif type(opts.ensure_installed) ~= "table" then
        return require("util.init").error("`nvim-treesitter` opts.ensure_installed must be a table")
      end

      -- setup treesitter
      TS.setup(opts)
      require("util.treesitter").get_installed(true) -- initialize the installed langs

      -- install missing parsers
      local install = vim.tbl_filter(function(lang)
        return not require("util.treesitter").have(lang)
      end, opts.ensure_installed or {})
      if #install > 0 and not vim.g.dotfiles_bootstrap then
        require("util.treesitter").build(function()
          TS.install(install, { summary = true }):await(function()
            require("util.treesitter").get_installed(true) -- refresh the installed langs
          end)
        end)
      end

      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("tmm_treesitter", { clear = true }),
        callback = function(ev)
          local ft, lang = ev.match, vim.treesitter.language.get_lang(ev.match)
          if not require("util.treesitter").have(ft) then
            return
          end

          ---@param feat string
          ---@param query string
          local function enabled(feat, query)
            local f = opts[feat] or {}
            return f.enable ~= false
              and not (type(f.disable) == "table" and vim.tbl_contains(f.disable, lang))
              and require("util.treesitter").have(ft, query)
          end

          -- highlighting
          if enabled("highlight", "highlights") then
            pcall(vim.treesitter.start, ev.buf)
          end

          -- indents
          if enabled("indent", "indents") then
            require("util.init").set_default("indentexpr", "v:lua.require'util.treesitter'.indentexpr()")
          end

          -- folds
          if enabled("folds", "folds") then
            if require("util.init").set_default("foldmethod", "expr") then
              require("util.init").set_default("foldexpr", "v:lua.require'util.treesitter'.foldexpr()")
            end
          end
        end,
      })
    end,
  },

  -- nvim-treesitter-textobjects (https://github.com/nvim-treesitter/nvim-treesitter-textobjects)
  {
    "nvim-treesitter/nvim-treesitter-textobjects",
    branch = "main",
    event = "VeryLazy",
    opts = {
      move = {
        enable = true,
        set_jumps = true,
        keys = {
          goto_next_start = { ["]f"] = "@function.outer", ["]a"] = "@parameter.inner" },
          goto_next_end = { ["]F"] = "@function.outer", ["]A"] = "@parameter.inner" },
          goto_previous_start = { ["[f"] = "@function.outer", ["[a"] = "@parameter.inner" },
          goto_previous_end = { ["[F"] = "@function.outer", ["[A"] = "@parameter.inner" },
        },
      },
    },
    config = function(_, opts)
      local TS = require("nvim-treesitter-textobjects")
      if not TS.setup then
        require("util.init").error("Please use `:Lazy` and update `nvim-treesitter`")
        return
      end
      TS.setup(opts)

      local function attach(buf)
        local ft = vim.bo[buf].filetype
        if not (vim.tbl_get(opts, "move", "enable") and require("util.treesitter").have(ft, "textobjects")) then
          return
        end
        ---@type table<string, table<string, string>>
        local moves = vim.tbl_get(opts, "move", "keys") or {}

        for method, keymaps in pairs(moves) do
          for key, query in pairs(keymaps) do
            local queries = type(query) == "table" and query or { query }
            local parts = {}
            for _, q in ipairs(queries) do
              local part = q:gsub("@", ""):gsub("%..*", "")
              part = part:sub(1, 1):upper() .. part:sub(2)
              table.insert(parts, part)
            end
            local desc = table.concat(parts, " or ")
            desc = (key:sub(1, 1) == "[" and "Prev " or "Next ") .. desc
            desc = desc .. (key:sub(2, 2) == key:sub(2, 2):upper() and " End" or " Start")
            vim.keymap.set({ "n", "x", "o" }, key, function()
              if vim.wo.diff and key:find("[cC]") then
                return vim.cmd("normal! " .. key)
              end
              require("nvim-treesitter-textobjects.move")[method](query, "textobjects")
            end, {
              buffer = buf,
              desc = desc,
              silent = true,
            })
          end
        end
      end

      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("tmm_treesitter_textobjects", { clear = true }),
        callback = function(ev)
          attach(ev.buf)
        end,
      })
      vim.tbl_map(attach, vim.api.nvim_list_bufs())
    end,
  },

  -- nvim-ts-autotag (https://github.com/windwp/nvim-ts-autotag)
  {
    "windwp/nvim-ts-autotag",
    event = "VeryLazy",
    opts = {},
  },

  -- nvim-treesitter-context (https://github.com/nvim-treesitter/nvim-treesitter-context)
  {
    "nvim-treesitter/nvim-treesitter-context",
    event = "VeryLazy",
    opts = function()
      local tsc = require("treesitter-context")
      require("snacks")
        .toggle({
          name = "Treesitter Context",
          get = tsc.enabled,
          set = function(state)
            if state then
              tsc.enable()
            else
              tsc.disable()
            end
          end,
        })
        :map("<leader>ut")
      return {
        max_lines = 3,
        mode = "cursor",
        multiwindow = true,
      }
    end,
    keys = {
      {
        "[c",
        function()
          require("treesitter-context").go_to_context(vim.v.count1)
        end,
        desc = "Jump to context",
      },
    },
  },

  -- oil.nvim (https://github.com/stevearc/oil.nvim)
  {
    "stevearc/oil.nvim",
    lazy = false,
    dependencies = {
      { "nvim-mini/mini.icons", opts = {} },
      {
        "malewicz1337/oil-git.nvim",
        opts = {
          ignore_gitsigns_update = true,
        },
        config = function(_, opts)
          require("oil-git").setup(opts)

          -- oil-git.nvim defaults to `git status --porcelain --ignored` from
          -- the repo root. In large repositories that can take a long time
          -- before any status appears. Scope status to the Oil directory and
          -- avoid ignored files; this keeps current-directory file and child
          -- directory statuses fast without changing the Oil UI integration.
          local git = require("oil-git.git")
          local path = require("oil-git.path")
          local trie = require("oil-git.trie")
          local get_root_async = git.get_root_async
          local invalidate_cache = git.invalidate_cache
          local uv = vim.uv or vim.loop
          local cache = {
            dir = nil,
            git_root = nil,
            timestamp = 0,
            status = {},
            status_trie = nil,
          }

          local function relative_path(root, dir)
            dir = path.remove_trailing_slash(dir)
            local rel = vim.fs.relpath(root, dir)
            if not rel or rel == "" then
              return "."
            end
            return rel
          end

          local function parse_status(output, git_root)
            local status = {}
            local status_trie = trie.create_node()

            local records = vim.split(output, "\0", { plain = true, trimempty = true })
            local index = 1

            while index <= #records do
              local record = records[index]
              if #record >= 4 then
                local status_code = record:sub(1, 2)
                local filepath = record:sub(4)

                -- With -z, the destination comes first; skip the source record.
                if status_code:find("[RC]") then
                  index = index + 1
                end

                if filepath:sub(1, 2) == "./" then
                  filepath = filepath:sub(3)
                end

                local is_directory = filepath:sub(-1) == "/"
                local abs_path = path.join(git_root, path.git_to_os(filepath))
                abs_path = path.remove_trailing_slash(abs_path)
                status[abs_path] = status_code
                trie.insert(status_trie, abs_path, status_code, git_root, is_directory)
              end
              index = index + 1
            end

            return status, status_trie
          end

          git.invalidate_cache = function(...)
            cache.dir = nil
            cache.git_root = nil
            cache.timestamp = 0
            cache.status = {}
            cache.status_trie = nil
            return invalidate_cache(...)
          end

          git.get_status_async = function(dir, callback)
            get_root_async(dir, function(git_root)
              if not git_root then
                callback({}, nil, nil)
                return
              end

              local now = uv.now()
              if cache.dir == dir and cache.git_root == git_root and now - cache.timestamp < 500 then
                callback(cache.status, cache.status_trie, cache.git_root)
                return
              end

              local rel_dir = relative_path(git_root, dir)
              vim.system({
                "git",
                "status",
                "--porcelain=v1",
                "-z",
                "--untracked-files=normal",
                "--ignored=no",
                "--",
                rel_dir,
              }, { cwd = git_root }, function(result)
                if result.code ~= 0 then
                  vim.schedule(function()
                    callback({}, nil, nil)
                  end)
                  return
                end

                local status, status_trie = parse_status(result.stdout or "", git_root)
                cache.dir = dir
                cache.git_root = git_root
                cache.timestamp = uv.now()
                cache.status = status
                cache.status_trie = status_trie

                vim.schedule(function()
                  callback(status, status_trie, git_root)
                end)
              end)
            end)
          end
        end,
      },
    },
    keys = {
      { "<leader>e", "<cmd>Oil<cr>", desc = "Explorer Oil", remap = true },
    },
    opts = {
      keymaps = {
        ["<C-h>"] = false,
        ["<C-l>"] = false,
        ["<C-r>"] = "actions.refresh",
        ["<C-s>"] = { "actions.select", opts = { horizontal = true } },
        ["<C-v>"] = { "actions.select", opts = { vertical = true } },
      },
    },
    config = function(_, opts)
      -- helper function to parse output
      local function parse_output(proc)
        local result = proc:wait()
        local ret = {}
        if result.code == 0 then
          for line in vim.gsplit(result.stdout, "\n", { plain = true, trimempty = true }) do
            -- Remove trailing slash
            line = line:gsub("/$", "")
            ret[line] = true
          end
        end
        return ret
      end

      -- build git status cache
      local function new_git_status()
        return setmetatable({}, {
          __index = function(self, key)
            local ignore_proc = vim.system(
              { "git", "ls-files", "--ignored", "--exclude-standard", "--others", "--directory" },
              {
                cwd = key,
                text = true,
              }
            )
            local tracked_proc = vim.system({ "git", "ls-tree", "HEAD", "--name-only" }, {
              cwd = key,
              text = true,
            })
            local ret = {
              ignored = parse_output(ignore_proc),
              tracked = parse_output(tracked_proc),
            }
            rawset(self, key, ret)
            return ret
          end,
        })
      end
      local git_status = new_git_status()

      -- Clear git status cache on refresh
      local refresh = require("oil.actions").refresh
      local orig_refresh = refresh.callback
      refresh.callback = function(...)
        git_status = new_git_status()
        orig_refresh(...)
      end

      opts.view_options = {
        is_hidden_file = function(name, bufnr)
          local dir = require("oil").get_current_dir(bufnr)
          local is_dotfile = vim.startswith(name, ".") and name ~= ".."
          -- if no local directory (e.g. for ssh connections), just hide dotfiles
          if not dir then
            return is_dotfile
          end
          -- dotfiles are considered hidden unless tracked
          if is_dotfile then
            return not git_status[dir].tracked[name]
          else
            -- Check if file is gitignored
            return git_status[dir].ignored[name]
          end
        end,
      }

      require("oil").setup(opts)
    end,
  },

  -- rustaceanvim (https://github.com/mrcjkb/rustaceanvim)
  {
    "mrcjkb/rustaceanvim",
    ft = { "rust" },
    opts = {
      server = {
        on_attach = function(_, bufnr)
          vim.keymap.set("n", "<leader>cR", function()
            vim.cmd.RustLsp("codeAction")
          end, { desc = "Code Action", buffer = bufnr })
          vim.keymap.set("n", "<leader>dr", function()
            vim.cmd.RustLsp("debuggables")
          end, { desc = "Rust Debuggables", buffer = bufnr })
        end,
        default_settings = {
          -- rust-analyzer language server configuration
          ["rust-analyzer"] = {
            cargo = {
              allFeatures = true,
              loadOutDirsFromCheck = true,
              buildScripts = {
                enable = true,
              },
            },
            checkOnSave = true,
            diagnostics = {
              enable = true,
            },
            procMacro = {
              enable = true,
            },
            files = {
              exclude = {
                ".direnv",
                ".git",
                ".jj",
                ".github",
                ".gitlab",
                "bin",
                "node_modules",
                "target",
                "venv",
                ".venv",
              },
              -- Avoid Roots Scanned hanging, see https://github.com/rust-lang/rust-analyzer/issues/12613#issuecomment-2096386344
              watcher = "client",
            },
          },
        },
      },
    },
    config = function(_, opts)
      -- if LazyVim.has("mason.nvim") then
      --   local codelldb = vim.fn.exepath("codelldb")
      --   local codelldb_lib_ext = io.popen("uname"):read("*l") == "Linux" and ".so" or ".dylib"
      --   local library_path = vim.fn.expand("$MASON/opt/lldb/lib/liblldb" .. codelldb_lib_ext)
      --   opts.dap = {
      --     adapter = require("rustaceanvim.config").get_codelldb_adapter(codelldb, library_path),
      --   }
      -- end
      vim.g.rustaceanvim = vim.tbl_deep_extend("keep", vim.g.rustaceanvim or {}, opts or {})
      if vim.fn.executable("rust-analyzer") == 0 then
        require("util.init").error(
          "**rust-analyzer** not found in PATH, please install it.\nhttps://rust-analyzer.github.io/",
          { title = "rustaceanvim" }
        )
      end
    end,
  },

  -- snacks.nvim (https://github.com/folke/snacks.nvim)
  {
    "folke/snacks.nvim",
    lazy = false,
    priority = 1001,
    opts = {
      bigfile = { enabled = true },
      dim = {
        animate = { enabled = false },
      },
      indent = {
        enabled = true,
        animate = { enabled = false },
      },
      input = { enabled = true },
      notifier = {
        enabled = true,
        icons = {
          error = icons.diagnostics.Error,
          warn = icons.diagnostics.Warn,
          info = icons.diagnostics.Info,
          debug = icons.misc.Bug,
          trace = " ",
        },
      },
      picker = {
        actions = {
          flash = function(picker)
            require("flash").jump({
              pattern = "^",
              label = { after = { 0, 0 } },
              search = {
                mode = "search",
                exclude = {
                  function(win)
                    return vim.bo[vim.api.nvim_win_get_buf(win)].filetype ~= "snacks_picker_list"
                  end,
                },
              },
              action = function(match)
                local idx = picker.list:row2idx(match.pos[1])
                picker.list:_move(idx, true, true)
              end,
            })
          end,
          toggle_cwd = function(p)
            local root = require("util.root").get({ buf = p.input.filter.current_buf, normalize = true })
            local cwd = vim.fs.normalize((vim.uv or vim.loop).cwd() or ".")
            local current = p:cwd()
            p:set_cwd(current == root and cwd or root)
            p:find()
          end,
          trouble_open = function(...)
            return require("trouble.sources.snacks").actions.trouble_open.action(...)
          end,
        },
        formatters = {
          file = {
            truncate = 80,
          },
        },
        win = {
          input = {
            keys = {
              ["s"] = { "flash" },
              ["<a-c>"] = { "toggle_cwd", mode = { "n", "i" } },
              ["<a-s>"] = { "flash", mode = { "n", "i" } },
              ["<a-t>"] = { "trouble_open", mode = { "n", "i" } },
            },
          },
        },
      },
      quickfile = { enabled = true },
      scope = { enabled = true },
      toggle = {
        enabled = true,
        map = require("util.init").safe_keymap_set,
        notify = true,
        which_key = true,
      },
      words = { enabled = true },
    },
    keys = function()
      local snacks = require("snacks")
      local pick = require("util.pick")

      -- stylua: ignore
      return {
        { "<leader>un", function() snacks.notifier.hide() end, desc = "Dismiss All Notifications" },

        { "<leader>,", function() snacks.picker.buffers() end, desc = "Buffers" },
        { "<leader>/", pick("grep"), desc = "Grep (Root Dir)" },
        { "<leader>:", function() snacks.picker.command_history() end, desc = "Command History" },
        { "<leader><space>", pick("files"), desc = "Find Files (Root Dir)" },
        { "<leader>n", function() snacks.picker.notifications() end, desc = "Notification History" },
        -- find
        { "<leader>fb", function() snacks.picker.buffers() end, desc = "Buffers" },
        { "<leader>fB", function() snacks.picker.buffers({ hidden = true, nofile = true }) end, desc = "Buffers (all)" },
        { "<leader>fc", pick.config_files(), desc = "Find Config File" },
        { "<leader>ff", pick("files"), desc = "Find Files (Root Dir)" },
        { "<leader>fF", pick("files", { root = false }), desc = "Find Files (cwd)" },
        { "<leader>fg", function() snacks.picker.git_files() end, desc = "Find Files (git-files)" },
        { "<leader>fr", pick("recent"), desc = "Recent" },
        { "<leader>fR", function() snacks.picker.recent({ filter = { cwd = true }}) end, desc = "Recent (cwd)" },
        { "<leader>fp", function() snacks.picker.projects() end, desc = "Projects" },
        -- git
        { "<leader>gd", function() snacks.picker.git_diff() end, desc = "Git Diff (hunks)" },
        { "<leader>gD", function() snacks.picker.git_diff({ base = "origin", group = true }) end, desc = "Git Diff (origin)" },
        { "<leader>gs", function() snacks.picker.git_status() end, desc = "Git Status" },
        { "<leader>gS", function() snacks.picker.git_stash() end, desc = "Git Stash" },
        { "<leader>gi", function() snacks.picker.gh_issue() end, desc = "GitHub Issues (open)" },
        { "<leader>gI", function() snacks.picker.gh_issue({ state = "all" }) end, desc = "GitHub Issues (all)" },
        { "<leader>gp", function() snacks.picker.gh_pr() end, desc = "GitHub Pull Requests (open)" },
        { "<leader>gP", function() snacks.picker.gh_pr({ state = "all" }) end, desc = "GitHub Pull Requests (all)" },
        -- Grep
        { "<leader>sb", function() snacks.picker.lines() end, desc = "Buffer Lines" },
        { "<leader>sB", function() snacks.picker.grep_buffers() end, desc = "Grep Open Buffers" },
        { "<leader>sg", pick("grep"), desc = "Grep (Root Dir)" },
        { "<leader>sG", pick("grep", { root = false }), desc = "Grep (cwd)" },
        { "<leader>sp", function() snacks.picker.lazy() end, desc = "Search for Plugin Spec" },
        { "<leader>sw", pick("grep_word"), desc = "Visual selection or word (Root Dir)", mode = { "n", "x" } },
        { "<leader>sW", pick("grep_word", { root = false }), desc = "Visual selection or word (cwd)", mode = { "n", "x" } },
        -- search
        { '<leader>s"', function() snacks.picker.registers() end, desc = "Registers" },
        { '<leader>s/', function() snacks.picker.search_history() end, desc = "Search History" },
        { "<leader>sa", function() snacks.picker.autocmds() end, desc = "Autocmds" },
        { "<leader>sc", function() snacks.picker.command_history() end, desc = "Command History" },
        { "<leader>sC", function() snacks.picker.commands() end, desc = "Commands" },
        { "<leader>sd", function() snacks.picker.diagnostics() end, desc = "Diagnostics" },
        { "<leader>sD", function() snacks.picker.diagnostics_buffer() end, desc = "Buffer Diagnostics" },
        { "<leader>sh", function() snacks.picker.help() end, desc = "Help Pages" },
        { "<leader>sH", function() snacks.picker.highlights() end, desc = "Highlights" },
        { "<leader>si", function() snacks.picker.icons() end, desc = "Icons" },
        { "<leader>sj", function() snacks.picker.jumps() end, desc = "Jumps" },
        { "<leader>sk", function() snacks.picker.keymaps() end, desc = "Keymaps" },
        { "<leader>sl", function() snacks.picker.loclist() end, desc = "Location List" },
        { "<leader>sM", function() snacks.picker.man() end, desc = "Man Pages" },
        { "<leader>sm", function() snacks.picker.marks() end, desc = "Marks" },
        { "<leader>sR", function() snacks.picker.resume() end, desc = "Resume" },
        { "<leader>sq", function() snacks.picker.qflist() end, desc = "Quickfix List" },
        { "<leader>su", function() snacks.picker.undo() end, desc = "Undotree" },
        -- ui
        { "<leader>uC", function() snacks.picker.colorschemes() end, desc = "Colorschemes" },
      }
    end,
    config = function(_, opts)
      local notify = vim.notify
      require("snacks").setup(opts)
      -- HACK: restore vim.notify after snacks setup and let noice.nvim take over
      -- this is needed to have early notifications show up in noice history
      if require("util.init").has("noice.nvim") then
        vim.notify = notify
      end
    end,
  },

  -- trouble.nvim (https://github.com/folke/trouble.nvim)
  {
    "folke/trouble.nvim",
    cmd = { "Trouble" },
    opts = {
      modes = {
        lsp = {
          win = { position = "right" },
        },
      },
    },
    keys = {
      { "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", desc = "Diagnostics (Trouble)" },
      { "<leader>xX", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", desc = "Buffer Diagnostics (Trouble)" },
      { "<leader>cs", "<cmd>Trouble symbols toggle<cr>", desc = "Symbols (Trouble)" },
      { "<leader>cS", "<cmd>Trouble lsp toggle<cr>", desc = "LSP references/definitions/... (Trouble)" },
      { "<leader>xL", "<cmd>Trouble loclist toggle<cr>", desc = "Location List (Trouble)" },
      { "<leader>xQ", "<cmd>Trouble qflist toggle<cr>", desc = "Quickfix List (Trouble)" },
      {
        "[q",
        function()
          if require("trouble").is_open() then
            require("trouble").prev({ skip_groups = true, jump = true })
          else
            local ok, err = pcall(vim.cmd.cprev)
            if not ok then
              vim.notify(err, vim.log.levels.ERROR)
            end
          end
        end,
        desc = "Previous Trouble/Quickfix Item",
      },
      {
        "]q",
        function()
          if require("trouble").is_open() then
            require("trouble").next({ skip_groups = true, jump = true })
          else
            local ok, err = pcall(vim.cmd.cnext)
            if not ok then
              vim.notify(err, vim.log.levels.ERROR)
            end
          end
        end,
        desc = "Next Trouble/Quickfix Item",
      },
    },
  },

  -- ts-comments.nvim (https://github.com/folke/ts-comments.nvim)
  {
    "folke/ts-comments.nvim",
    event = "VeryLazy",
    opts = {},
  },

  -- twoslash-queries.nvim (https://github.com/marilari88/twoslash-queries.nvim)
  {
    "marilari88/twoslash-queries.nvim",
    opts = {
      highlight = "Type",
      multi_line = true,
    },
    config = function(_, opts)
      local twoslash_queries = require("twoslash-queries")
      twoslash_queries.setup(opts)
      require("snacks").util.lsp.on({ name = "vtsls" }, function(buffer, client)
        require("twoslash-queries").attach(client, buffer)
      end)
    end,
  },

  -- vim-repeat (https://github.com/tpope/vim-repeat)
  {
    "tpope/vim-repeat",
    event = "VeryLazy",
  },

  -- which-key.nvim (https://github.com/folke/which-key.nvim)
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts_extend = { "spec" },
    opts = {
      defaults = {},
      icons = {
        -- mappings = false,
        colors = true,
        rules = false,
      },
      preset = "helix",
      spec = {
        {
          mode = { "n", "v" },
          { "<leader><tab>", group = "tabs" },
          { "<leader>a", group = "amp" },
          { "<leader>c", group = "code" },
          { "<leader>f", group = "file/find" },
          { "<leader>g", group = "git" },
          { "<leader>gh", group = "hunks" },
          { "<leader>q", group = "quit/session" },
          { "<leader>s", group = "search" },
          { "<leader>u", group = "ui" },
          { "<leader>x", group = "diagnostics/quickfix" },
          { "[", group = "prev" },
          { "]", group = "next" },
          { "g", group = "goto" },
          { "gs", group = "surround" },
          { "z", group = "fold" },
          {
            "<leader>b",
            group = "buffer",
            expand = function()
              return require("which-key.extras").expand.buf()
            end,
          },
          {
            "<leader>w",
            group = "windows",
            proxy = "<c-w>",
            expand = function()
              return require("which-key.extras").expand.win()
            end,
          },
          -- better descriptions
          { "gx", desc = "Open with system app" },
        },
      },
    },
    keys = {
      {
        "<leader>?",
        function()
          require("which-key").show({ global = false })
        end,
        desc = "Buffer Keymaps (which-key)",
      },
      {
        "<c-w><space>",
        function()
          require("which-key").show({ keys = "<c-w>", loop = true })
        end,
        desc = "Window Hydra Mode (which-key)",
      },
    },
    config = function(_, opts)
      local wk = require("which-key")
      wk.setup(opts)
    end,
  },

  -- tmm colorscheme (local, no plugin needed)
  {
    dir = vim.fn.stdpath("config"),
    dependencies = {
      -- nvim-colorizer.lua (https://github.com/catgoose/nvim-colorizer.lua)
      {
        "catgoose/nvim-colorizer.lua",
        event = "BufReadPre",
        opts = {
          filetypes = { "*", "!lazy" },
          user_default_options = {
            names = false,
          },
        },
      },
    },
    lazy = false,
    priority = 1000,
    config = function()
      vim.cmd.colorscheme("tmm")
    end,
  },
}
