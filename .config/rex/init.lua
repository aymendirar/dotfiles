rex.bind("cmd+s", "client.sidebar.toggle")

-- ctrl+f prefix shared with herdr and tmux
rex.bind("ctrl+f>f", "pane.split", { direction = "down" })
rex.bind("ctrl+f>v", "pane.split", { direction = "right" })

rex.bind("ctrl+f>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+f>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+f>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+f>l", "pane.focus", { direction = "right" })

-- rex resize amounts are percentages, while tmux uses cells
rex.bind("ctrl+f>ctrl+h", "pane.resize", { direction = "left", amount = 5 })
rex.bind("ctrl+f>ctrl+j", "pane.resize", { direction = "down", amount = 5 })
rex.bind("ctrl+f>ctrl+k", "pane.resize", { direction = "up", amount = 5 })
rex.bind("ctrl+f>ctrl+l", "pane.resize", { direction = "right", amount = 5 })

rex.bind("ctrl+f>c", "client.tab.new")
rex.bind("ctrl+f>w", "client.tab.close")
rex.bind("ctrl+f>n", "client.tab.next")
rex.bind("ctrl+f>p", "client.tab.previous")
rex.bind("ctrl+f>.", "client.tab.next")
rex.bind("ctrl+f>,", "client.tab.previous")
rex.bind("ctrl+shift+left", "client.tab.move", { direction = "backward" })
rex.bind("ctrl+shift+right", "client.tab.move", { direction = "forward" })

-- herdr workspaces map to rex sessions, and agents map to tabs
rex.bind("ctrl+f>u", "session.next")
rex.bind("ctrl+f>y", "session.previous")
rex.bind("ctrl+f>shift+o", "session.switch")

rex.bind("ctrl+f>z", "pane.zoom")
rex.bind("ctrl+f>x", "pane.close")

-- rex has no copy-mode action; send ctrl+f through for nested terminals
rex.bind("ctrl+f>ctrl+f", "pane.send_key", { key = "ctrl+f" })

rex.action {
  name = "catppuccin_macchiato",
  title = "Apply Catppuccin Macchiato",
  run = function(ctx, args)
    rex.client.queue("client.theme.import", {
      path = os.getenv("HOME") .. "/.config/rex/themes/catppuccin-macchiato.conf",
    })
  end,
}
