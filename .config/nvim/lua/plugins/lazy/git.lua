return {
  {
    "lewis6991/gitsigns.nvim",
    cmd = "Gitsigns",
    event = { "BufReadPre", "BufNewFile" },
    keys = {
      {
        "B",
        function()
          require("gitsigns").blame_line()
        end,
        desc = "PR for current line",
      },
    },
    config = function()
      require("gitsigns").setup({
        gh = true,
        current_line_blame = true,
        current_line_blame_opts = {
          delay = 50,
        },
      })

      -- OSC 8 links are not clickable in every terminal, so keep PR URLs visible and selectable
      local gh = require("gitsigns.gh")
      local create_pr_linespec = gh.create_pr_linespec
      gh.create_pr_linespec = function(...)
        local linespec = create_pr_linespec(...)
        for _, part in ipairs(linespec) do
          if part[3] then
            part[1] = part[3]
          end
        end
        return linespec
      end
    end,
  },
  {
    "ruifm/gitlinker.nvim",
    event = "VeryLazy",
    config = function()
      require("gitlinker").setup({
        opts = {
          remote = nil, -- force the use of a specific remote
          -- adds current line nr in the url for normal mode
          add_current_line_on_normal_mode = true,
          -- callback for what to do with the url
          action_callback = require("gitlinker.actions").copy_to_clipboard,
          -- print the url after performing the action
          print_url = true,
        },
        callbacks = {
          ["github.com"] = require("gitlinker.hosts").get_github_type_url,
          ["gitlab.com"] = require("gitlinker.hosts").get_gitlab_type_url,
          ["try.gitea.io"] = require("gitlinker.hosts").get_gitea_type_url,
          ["codeberg.org"] = require("gitlinker.hosts").get_gitea_type_url,
          ["bitbucket.org"] = require("gitlinker.hosts").get_bitbucket_type_url,
          ["try.gogs.io"] = require("gitlinker.hosts").get_gogs_type_url,
          ["git.sr.ht"] = require("gitlinker.hosts").get_srht_type_url,
          ["git.launchpad.net"] = require("gitlinker.hosts").get_launchpad_type_url,
          ["repo.or.cz"] = require("gitlinker.hosts").get_repoorcz_type_url,
          ["git.kernel.org"] = require("gitlinker.hosts").get_cgit_type_url,
          ["git.savannah.gnu.org"] = require("gitlinker.hosts").get_cgit_type_url,
        },
        -- default mapping to call url generation with action_callback
        mappings = "<leader>gy",
      })
    end,
  },
  { "akinsho/git-conflict.nvim", version = "*", config = true },
  {
    "kdheepak/lazygit.nvim",
    cmd = {
      "LazyGit",
      "LazyGitConfig",
      "LazyGitCurrentFile",
      "LazyGitFilter",
      "LazyGitFilterCurrentFile",
    },
    -- optional for floating window border decoration
    dependencies = {
      "nvim-lua/plenary.nvim",
    },
    -- setting the keybinding for LazyGit with 'keys' is recommended in
    -- order to load the plugin when the command is run for the first time
    keys = {
      { "<leader>lg", "<cmd>LazyGit<cr>", desc = "LazyGit" },
    },
  },
}
