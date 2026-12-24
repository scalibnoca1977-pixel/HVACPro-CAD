//go:build !windows

package main

import "fmt"

func main() {
	fmt.Println("暖通设计院CAD插件 - 侧边常驻拖窗面板仅用于 Windows CAD 环境 (请交叉编译为 windows/amd64 或 windows/386)。")
}
