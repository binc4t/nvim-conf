# NVIM-CONFIG
osc52-yank.lua  
定义了一个函数 `osc52_yank`，用于将选中的文本复制到系统剪贴板。该函数使用了 OSC 52 协议，通过发送特定的控制序列来实现跨终端的剪贴板共享。  
`<leader>y` 复制到系统剪贴板  
`<leader>ry`复制文件的引用到系统剪贴板，用于喂给claude-code，例如 `@src/monitor.go:L59-L63`
