//go:build windows

package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
	"unsafe"
)

const (
	panelWindowClass = "GeekLabHVACPanelClass"
	panelWindowTitle = "GeekLab 暖通社 v5.0"

	idSearchEdit = 1001
	idTimerSync  = 2001

	// Win32 Window Styles
	wsPopup       = 0x80000000
	wsChild       = 0x40000000
	wsVisible     = 0x10000000
	wsClipChild   = 0x02000000
	wsThickFrame  = 0x00040000
	esAutoHScroll = 0x0080

	wsExToolWindow = 0x00000080
	wsExTopMost    = 0x00000008

	// Win32 Messages
	wmDestroy       = 0x0002
	wmSize          = 0x0005
	wmPaint         = 0x000F
	wmClose         = 0x0010
	wmEraseBkgnd    = 0x0014
	wmSetCursor     = 0x0020
	wmGetMinMaxInfo = 0x0024
	wmSetFont       = 0x0030
	wmNCHitTest     = 0x0084
	wmNCLButtonDown = 0x00A1
	wmCommand       = 0x0111
	wmTimer         = 0x0113
	wmCtlColorEdit  = 0x0133
	wmMouseMove     = 0x0200
	wmLButtonDown   = 0x0201
	wmLButtonUp     = 0x0202
	wmMouseWheel    = 0x020A
	wmEnterSizeMove = 0x0231
	wmExitSizeMove  = 0x0232
	wmMouseLeave    = 0x02A3
	wmDPIChanged    = 0x02E0

	emSetCueBanner = 0x1501
	enChange       = 0x0300

	htClient      = 1
	htCaption     = 2
	htLeft        = 10
	htRight       = 11
	htTop         = 12
	htTopLeft     = 13
	htTopRight    = 14
	htBottom      = 15
	htBottomLeft  = 16
	htBottomRight = 17

	swHide           = 0
	swShowNoActivate = 4
	swShow           = 5

	swpNoSize     = 0x0001
	swpNoMove     = 0x0002
	swpNoZOrder   = 0x0004
	swpNoActivate = 0x0010

	csHRedraw = 0x0002
	csVRedraw = 0x0001

	idcArrow  = 32512
	idcHand   = 32649
	idcSizeWE = 32644
	idcSizeNS = 32645

	dtLeft        = 0x00000000
	dtCenter      = 0x00000001
	dtRight       = 0x00000002
	dtVCenter     = 0x00000004
	dtSingleLine  = 0x00000020
	dtNoPrefix    = 0x00000800
	dtEndEllipsis = 0x00008000

	transparentMode = 1
	srccopy         = 0x00CC0020
	psSolid         = 0
	tmeLeave        = 0x00000002
)

var (
	hwndTopMost   = ^uintptr(0) // (HWND)-1
	hwndNoTopMost = ^uintptr(1) // (HWND)-2

	procRegisterClassExW  = modUser32.NewProc("RegisterClassExW")
	procCreateWindowExW   = modUser32.NewProc("CreateWindowExW")
	procDefWindowProcW    = modUser32.NewProc("DefWindowProcW")
	procGetMessageW       = modUser32.NewProc("GetMessageW")
	procTranslateMessage  = modUser32.NewProc("TranslateMessage")
	procDispatchMessageW  = modUser32.NewProc("DispatchMessageW")
	procPostQuitMessage   = modUser32.NewProc("PostQuitMessage")
	procDestroyWindow     = modUser32.NewProc("DestroyWindow")
	procBeginPaint        = modUser32.NewProc("BeginPaint")
	procEndPaint          = modUser32.NewProc("EndPaint")
	procInvalidateRect    = modUser32.NewProc("InvalidateRect")
	procGetClientRect     = modUser32.NewProc("GetClientRect")
	procSetWindowPos      = modUser32.NewProc("SetWindowPos")
	procMoveWindow        = modUser32.NewProc("MoveWindow")
	procLoadCursorW       = modUser32.NewProc("LoadCursorW")
	procSetCursor         = modUser32.NewProc("SetCursor")
	procSetTimer          = modUser32.NewProc("SetTimer")
	procKillTimer         = modUser32.NewProc("KillTimer")
	procFillRect          = modUser32.NewProc("FillRect")
	procFrameRect         = modUser32.NewProc("FrameRect")
	procDrawTextW         = modUser32.NewProc("DrawTextW")
	procSendMessageW      = modUser32.NewProc("SendMessageW")
	procReleaseCapture    = modUser32.NewProc("ReleaseCapture")
	procSetCapture        = modUser32.NewProc("SetCapture")
	procTrackMouseEvent   = modUser32.NewProc("TrackMouseEvent")
	procScreenToClient    = modUser32.NewProc("ScreenToClient")
	procSetFocus          = modUser32.NewProc("SetFocus")

	procCreateCompatibleDC     = modGdi32.NewProc("CreateCompatibleDC")
	procCreateCompatibleBitmap = modGdi32.NewProc("CreateCompatibleBitmap")
	procDeleteDC               = modGdi32.NewProc("DeleteDC")
	procSelectObject           = modGdi32.NewProc("SelectObject")
	procDeleteObject           = modGdi32.NewProc("DeleteObject")
	procBitBlt                 = modGdi32.NewProc("BitBlt")
	procCreateSolidBrush       = modGdi32.NewProc("CreateSolidBrush")
	procCreatePen              = modGdi32.NewProc("CreatePen")
	procSetBkMode              = modGdi32.NewProc("SetBkMode")
	procSetBkColor             = modGdi32.NewProc("SetBkColor")
	procSetTextColor           = modGdi32.NewProc("SetTextColor")
	procCreateFontW            = modGdi32.NewProc("CreateFontW")
	procMoveToEx               = modGdi32.NewProc("MoveToEx")
	procLineTo                 = modGdi32.NewProc("LineTo")
	procRoundRect              = modGdi32.NewProc("RoundRect")
	procEllipse                = modGdi32.NewProc("Ellipse")
	procIntersectClipRect      = modGdi32.NewProc("IntersectClipRect")
	procSaveDC                 = modGdi32.NewProc("SaveDC")
	procRestoreDC              = modGdi32.NewProc("RestoreDC")

	procGetModuleHandleW = modKernel32.NewProc("GetModuleHandleW")
)

type wndClassExW struct {
	cbSize        uint32
	style         uint32
	lpfnWndProc   uintptr
	cbClsExtra    int32
	cbWndExtra    int32
	hInstance     uintptr
	hIcon         uintptr
	hCursor       uintptr
	hbrBackground uintptr
	lpszMenuName  *uint16
	lpszClassName *uint16
	hIconSm       uintptr
}

type winPoint struct {
	X, Y int32
}

type winMsg struct {
	Hwnd    uintptr
	Message uint32
	WParam  uintptr
	LParam  uintptr
	Time    uint32
	Pt      winPoint
}

type paintStruct struct {
	Hdc         uintptr
	FErase      int32
	RcPaint     winRect
	FRestore    int32
	FIncUpdate  int32
	RgbReserved [32]byte
}

type trackMouseEventStruct struct {
	cbSize      uint32
	dwFlags     uint32
	hwndTrack   uintptr
	dwHoverTime uint32
}

type minMaxInfo struct {
	ptReserved     winPoint
	ptMaxSize      winPoint
	ptMaxPosition  winPoint
	ptMinTrackSize winPoint
	ptMaxTrackSize winPoint
}

type colorPalette struct {
	bg        uint32
	titleBg   uint32
	titleFg   uint32
	stripBg   uint32
	catBg     uint32
	catHover  uint32
	btnBg     uint32
	btnHover  uint32
	btnActive uint32
	editBg    uint32
	editFg    uint32
	border    uint32
	text      uint32
	muted     uint32
	accent    uint32
	badgeFg   uint32
	footerBg  uint32
	okDot     uint32
	warnDot   uint32
	scrollTrk uint32
	scrollThm uint32
}

func rgb(r, g, b uint8) uint32 {
	return uint32(r) | (uint32(g) << 8) | (uint32(b) << 16)
}

func getThemeColors(theme string) colorPalette {
	if theme == ThemeLight {
		// Crisp Monochrome Engineering Blueprint Light (White paper + Ink black, zero blue)
		return colorPalette{
			bg:        rgb(255, 255, 255),
			titleBg:   rgb(20, 20, 20),
			titleFg:   rgb(255, 255, 255),
			stripBg:   rgb(245, 245, 245),
			catBg:     rgb(242, 242, 242),
			catHover:  rgb(230, 230, 230),
			btnBg:     rgb(255, 255, 255),
			btnHover:  rgb(236, 236, 236),
			btnActive: rgb(20, 20, 20),
			editBg:    rgb(255, 255, 255),
			editFg:    rgb(17, 17, 17),
			border:    rgb(204, 204, 204),
			text:      rgb(17, 17, 17),
			muted:     rgb(102, 102, 102),
			accent:    rgb(20, 20, 20),
			badgeFg:   rgb(51, 51, 51),
			footerBg:  rgb(246, 246, 246),
			okDot:     rgb(20, 20, 20),
			warnDot:   rgb(153, 153, 153),
			scrollTrk: rgb(242, 242, 242),
			scrollThm: rgb(168, 168, 168),
		}
	}
	// Pure Monochrome Graphite Dark (Charcoal + White, zero blue)
	return colorPalette{
		bg:        rgb(24, 24, 24),
		titleBg:   rgb(12, 12, 12),
		titleFg:   rgb(245, 245, 245),
		stripBg:   rgb(30, 30, 30),
		catBg:     rgb(38, 38, 38),
		catHover:  rgb(52, 52, 52),
		btnBg:     rgb(30, 30, 30),
		btnHover:  rgb(50, 50, 50),
		btnActive: rgb(235, 235, 235),
		editBg:    rgb(18, 18, 18),
		editFg:    rgb(242, 242, 242),
		border:    rgb(68, 68, 68),
		text:      rgb(236, 236, 236),
		muted:     rgb(154, 154, 154),
		accent:    rgb(240, 240, 240),
		badgeFg:   rgb(198, 198, 198),
		footerBg:  rgb(18, 18, 18),
		okDot:     rgb(240, 240, 240),
		warnDot:   rgb(112, 112, 112),
		scrollTrk: rgb(20, 20, 20),
		scrollThm: rgb(96, 96, 96),
	}
}

type hitKind int

const (
	hitNone hitKind = iota
	hitTitleDrag
	hitCollapse
	hitClose
	hitDockLeft
	hitDockRight
	hitDockFloat
	hitPin
	hitTheme
	hitSendMode
	hitClearSearch
	hitToggleFav
	hitCategory
	hitCommand
	hitFooterStudio
	hitFooterSet
	hitFooterHelp
	hitAIExecute
	hitScrollThumb
)

type hitRegion struct {
	rect    Rect
	kind    hitKind
	index   int
	cmdCode string
	tip     string
	inBody  bool
}

type panelApp struct {
	hwnd        uintptr
	editHwnd    uintptr
	hInst       uintptr
	cadAuto     bool
	startedAt   time.Time
	seenCAD     bool
	hiddenByMin bool

	// Anti-freeze & re-entrancy guards
	inSync      bool
	inSizeMove  bool
	hasLastTop  bool
	lastWantTop bool
	cmdBusy     atomic.Bool
	statusMu    sync.Mutex
	pendingMsg  string

	state  PanelState
	groups []CategoryGroup
	query  string
	aiPlan *AIPlan
	dpi    float64

	cad       CADWindow
	lastCADRc Rect

	scrollY     int32
	contentH    int32
	bodyRect    Rect
	scrollRect  Rect
	thumbRect   Rect
	dragScroll  bool
	dragStartY  int32
	dragStartSc int32

	hits       []hitRegion
	hoverIdx   int
	tracking   bool
	statusText string

	fontTitle uintptr
	fontCat   uintptr
	fontBtn   uintptr
	fontCode  uintptr
	fontSmall uintptr
	editBrush uintptr
}

var gApp *panelApp

func (a *panelApp) s(px int32) int32 {
	return int32(float64(px)*a.dpi + 0.5)
}

func (a *panelApp) createFontsAndBrushes() {
	a.destroyFontsAndBrushes()
	yahei, _ := syscall.UTF16PtrFromString("Microsoft YaHei UI")
	consolas, _ := syscall.UTF16PtrFromString("Consolas")
	makeFont := func(h int32, weight int32, face *uint16) uintptr {
		f, _, _ := procCreateFontW.Call(
			uintptr(-a.s(h)), 0, 0, 0, uintptr(weight),
			0, 0, 0, 1, 0, 0, 5, 0, uintptr(unsafe.Pointer(face)),
		)
		return f
	}
	a.fontTitle = makeFont(13, 700, yahei)
	a.fontCat = makeFont(12, 700, yahei)
	a.fontBtn = makeFont(12, 400, yahei)
	a.fontCode = makeFont(11, 600, consolas)
	a.fontSmall = makeFont(11, 400, yahei)

	pal := getThemeColors(a.state.Theme)
	a.editBrush, _, _ = procCreateSolidBrush.Call(uintptr(pal.editBg))
	if a.editHwnd != 0 {
		procSendMessageW.Call(a.editHwnd, wmSetFont, a.fontBtn, 1)
	}
}

func (a *panelApp) destroyFontsAndBrushes() {
	for _, h := range []*uintptr{&a.fontTitle, &a.fontCat, &a.fontBtn, &a.fontCode, &a.fontSmall, &a.editBrush} {
		if *h != 0 {
			procDeleteObject.Call(*h)
			*h = 0
		}
	}
}

func (a *panelApp) layoutSearchBox(cw int32) {
	if a.editHwnd == 0 {
		return
	}
	if a.state.Collapsed {
		procShowWindow.Call(a.editHwnd, swHide)
		return
	}
	procShowWindow.Call(a.editHwnd, swShow)
	pad := a.s(8)
	top := a.s(32 + 28 + 5)
	editH := a.s(22)
	clearW := a.s(22)
	editW := cw - pad*2 - clearW - a.s(2)
	if editW < a.s(60) {
		editW = a.s(60)
	}
	procMoveWindow.Call(a.editHwnd, uintptr(pad+a.s(4)), uintptr(top+a.s(2)), uintptr(editW-a.s(6)), uintptr(editH-a.s(3)), 1)
}

func (a *panelApp) applyPosition(force bool) {
	work := GetWorkAreaForWindow(a.cad.Hwnd)
	if a.cad.Hwnd == 0 {
		work = GetWorkAreaForWindow(a.hwnd)
	}
	target := ComputeDockedRect(a.cad.Rect, work, a.state, a.dpi)
	cur, ok := getWindowRect(a.hwnd)
	if !force && ok && cur == target {
		return
	}
	procSetWindowPos.Call(
		a.hwnd,
		0,
		uintptr(target.Left),
		uintptr(target.Top),
		uintptr(target.Width()),
		uintptr(target.Height()),
		swpNoZOrder|swpNoActivate,
	)
}

func (a *panelApp) syncWithCAD() {
	if a.inSync || a.inSizeMove {
		return
	}
	a.inSync = true
	defer func() { a.inSync = false }()

	cads := FindCADWindows(a.hwnd)
	fg, _, _ := procGetForegroundWindow.Call()

	var chosen CADWindow
	// Prefer the foreground CAD if one is active, else keep existing valid CAD, else first detected.
	for _, c := range cads {
		if c.Hwnd == fg {
			chosen = c
			break
		}
	}
	if chosen.Hwnd == 0 && a.cad.Hwnd != 0 {
		for _, c := range cads {
			if c.Hwnd == a.cad.Hwnd {
				chosen = c
				break
			}
		}
	}
	if chosen.Hwnd == 0 && len(cads) > 0 {
		chosen = cads[0]
	}

	changed := chosen.Hwnd != a.cad.Hwnd || chosen.Title != a.cad.Title
	a.cad = chosen

	if chosen.Hwnd != 0 {
		a.seenCAD = true
		iconic := isWindowIconic(chosen.Hwnd)
		if iconic && !a.state.Pinned {
			if isWindowVisible(a.hwnd) {
				procShowWindow.Call(a.hwnd, swHide)
				a.hiddenByMin = true
			}
			return
		}
		if !iconic && a.hiddenByMin {
			procShowWindow.Call(a.hwnd, swShowNoActivate)
			a.hiddenByMin = false
		}
		// Keep panel docked when CAD moves or resizes
		if !iconic && a.state.DockMode != DockFloat && chosen.Rect != a.lastCADRc {
			a.lastCADRc = chosen.Rect
			a.applyPosition(false)
		}
	} else if a.cadAuto && a.seenCAD {
		// Exit cleanly once all previously connected CAD host windows have closed.
		procPostMessageW.Call(a.hwnd, wmClose, 0, 0)
		return
	}

	// Dynamic Z-order: stay above CAD while working in CAD, yield to other apps unless pinned.
	// CRITICAL: Only call SetWindowPos when wantTop actually changes to avoid DWM/message storms!
	wantTop := a.state.Pinned
	if !wantTop && fg != 0 {
		if fg == a.hwnd || fg == a.editHwnd || fg == a.cad.Hwnd {
			wantTop = true
		} else if a.cad.PID != 0 && getWindowPID(fg) == a.cad.PID {
			wantTop = true
		}
	}
	if !a.hasLastTop || wantTop != a.lastWantTop {
		a.hasLastTop = true
		a.lastWantTop = wantTop
		zTarget := hwndNoTopMost
		if wantTop {
			zTarget = hwndTopMost
		}
		procSetWindowPos.Call(a.hwnd, zTarget, 0, 0, 0, 0, swpNoMove|swpNoSize|swpNoActivate)
	}

	if changed {
		a.invalidate()
	}
}

func (a *panelApp) invalidate() {
	if a.hwnd != 0 {
		procInvalidateRect.Call(a.hwnd, 0, 0)
	}
}

func (a *panelApp) saveState() {
	_ = SavePanelState("", a.state)
}

func (a *panelApp) postStatusAsync(msg string) {
	a.statusMu.Lock()
	a.pendingMsg = msg
	a.statusMu.Unlock()
	if a.hwnd != 0 {
		procPostMessageW.Call(a.hwnd, wmAppCmdDone, 0, 0)
	}
}

func (a *panelApp) triggerCommand(code string) {
	// Special direct-launch fallbacks for Studio & Help if CAD isn't open
	if a.cad.Hwnd == 0 {
		if code == "HXSTUDIO" {
			if exe := a.findSiblingAsset("studio/HVACPro_Studio_x64.exe", "studio/HVACPro_Studio_x86.exe"); exe != "" {
				launchExternalFile(exe)
				a.statusText = "已直接启动: 焓湿图与计算工作站"
				a.invalidate()
				return
			}
		}
		if code == "HVHELP" {
			if doc := a.findSiblingAsset("docs/HVACPro_Manual.html", "../../使用说明书_离线网页版.html"); doc != "" {
				launchExternalFile(doc)
				a.statusText = "已打开离线使用说明书"
				a.invalidate()
				return
			}
		}
	}

	// Never block the Win32 UI thread on SendMessageTimeoutW or SendInput sleeps!
	if !a.cmdBusy.CompareAndSwap(false, true) {
		a.statusText = "正在向 CAD 投递上一条命令，请稍候..."
		a.invalidate()
		return
	}
	cadSnap := a.cad
	modeSnap := a.state.SendMode
	a.statusText = fmt.Sprintf("正在向 CAD 发送命令 %s ...", code)
	a.invalidate()

	go func() {
		defer a.cmdBusy.Store(false)
		method, err := DispatchCADCommand(cadSnap, code, modeSnap)
		if err != nil {
			a.postStatusAsync(err.Error())
			return
		}
		modeTag := "直通"
		if method == "KEYS" {
			modeTag = "键入"
		}
		a.postStatusAsync(fmt.Sprintf("已发送命令 %s (%s) -> %s", code, modeTag, cadSnap.Kind))
	}()
}

func (a *panelApp) findSiblingAsset(rels ...string) string {
	exe, err := os.Executable()
	if err != nil {
		return ""
	}
	base := filepath.Dir(filepath.Dir(exe)) // Contents/panel -> Contents
	for _, r := range rels {
		p := filepath.Join(base, filepath.FromSlash(r))
		if _, err := os.Stat(p); err == nil {
			return p
		}
	}
	return ""
}

func (a *panelApp) buildLayout(cw, ch int32) {
	a.hits = a.hits[:0]

	if a.state.Collapsed {
		a.hits = append(a.hits, hitRegion{
			rect: Rect{Left: 0, Top: 0, Right: cw, Bottom: a.s(36)},
			kind: hitCollapse,
			tip:  "展开 GeekLab 暖通社侧边拖窗",
		})
		a.hits = append(a.hits, hitRegion{
			rect: Rect{Left: 0, Top: a.s(36), Right: cw, Bottom: ch},
			kind: hitCollapse,
			tip:  "点击展开 GeekLab 暖通社面板",
		})
		return
	}

	titleH := a.s(32)
	stripH := a.s(28)
	searchH := a.s(34)
	footerH := a.s(54)

	// Titlebar buttons
	btnW := a.s(26)
	a.hits = append(a.hits, hitRegion{
		rect: Rect{Left: cw - btnW, Top: 0, Right: cw, Bottom: titleH},
		kind: hitClose,
		tip:  "关闭侧边拖窗 (在CAD中输入 HVPANEL 可随时重新打开)",
	})
	a.hits = append(a.hits, hitRegion{
		rect: Rect{Left: cw - btnW*2, Top: 0, Right: cw - btnW, Bottom: titleH},
		kind: hitCollapse,
		tip:  "收起为窄边栏，不遮挡绘图区",
	})
	a.hits = append(a.hits, hitRegion{
		rect: Rect{Left: 0, Top: 0, Right: cw - btnW*2, Bottom: titleH},
		kind: hitTitleDrag,
		tip:  "按住拖动到任意位置 (靠近CAD左右边自动吸附)",
	})

	// Control strip: [左靠] [右靠] [浮窗] [置顶] [明/暗] [模式]
	stripTop := titleH
	stripBot := titleH + stripH
	pad := a.s(5)
	pills := []struct {
		kind hitKind
		tip  string
	}{
		{hitDockLeft, "停靠吸附到 CAD 左侧边"},
		{hitDockRight, "停靠吸附到 CAD 右侧边"},
		{hitDockFloat, "自由浮动拖窗模式"},
		{hitPin, "切换全局置顶 / 仅随CAD前置"},
		{hitTheme, "切换深色工程主题 / 浅色经典主题"},
		{hitSendMode, "切换命令投递方式: 自动(COPYDATA+键入) / 纯键入"},
	}
	availW := cw - pad*2
	pillGap := a.s(3)
	pillW := (availW - pillGap*int32(len(pills)-1)) / int32(len(pills))
	for i, p := range pills {
		x0 := pad + int32(i)*(pillW+pillGap)
		x1 := x0 + pillW
		if i == len(pills)-1 {
			x1 = cw - pad
		}
		a.hits = append(a.hits, hitRegion{
			rect: Rect{Left: x0, Top: stripTop + a.s(4), Right: x1, Bottom: stripBot - a.s(4)},
			kind: p.kind,
			tip:  p.tip,
		})
	}

	// Search clear button
	clearW := a.s(22)
	a.hits = append(a.hits, hitRegion{
		rect: Rect{Left: cw - a.s(8) - clearW, Top: stripBot + a.s(5), Right: cw - a.s(8), Bottom: stripBot + a.s(27)},
		kind: hitClearSearch,
		tip:  "清空搜索/AI指令",
	})

	// Body & scrollbar area
	bodyTop := stripBot + searchH
	bodyBot := ch - footerH
	if bodyBot < bodyTop+a.s(40) {
		bodyBot = bodyTop + a.s(40)
	}
	sbW := a.s(8)
	a.bodyRect = Rect{Left: 0, Top: bodyTop, Right: cw - sbW, Bottom: bodyBot}
	a.scrollRect = Rect{Left: cw - sbW, Top: bodyTop, Right: cw, Bottom: bodyBot}

	// Build scrollable body items in virtual Y coordinates
	y := a.s(4)
	bodyW := a.bodyRect.Width()
	bPad := a.s(6)

	q := strings.TrimSpace(a.query)
	a.aiPlan = nil
	if q != "" {
		a.aiPlan = ParseNaturalIntent(q)
		if a.aiPlan != nil {
			cardH := a.s(64)
			a.hits = append(a.hits, hitRegion{
				rect:    Rect{Left: bPad, Top: y, Right: bodyW - bPad, Bottom: y + cardH},
				kind:    hitAIExecute,
				cmdCode: a.aiPlan.Command,
				tip:     fmt.Sprintf("点击确认执行AI识别方案: %s (%s) — %s", a.aiPlan.Title, a.aiPlan.Command, a.aiPlan.Risk),
				inBody:  true,
			})
			y += cardH + a.s(6)
		}
		matches := FilterCatalog(a.groups, q)
		y += a.s(22) // header label height
		rowH := a.s(27)
		gap := a.s(3)
		for _, item := range matches {
			a.hits = append(a.hits, hitRegion{
				rect:    Rect{Left: bPad, Top: y, Right: bodyW - bPad, Bottom: y + rowH},
				kind:    hitCommand,
				cmdCode: item.Code,
				tip:     item.Code + " - " + item.Desc,
				inBody:  true,
			})
			y += rowH + gap
		}
		if len(matches) == 0 && a.aiPlan == nil {
			y += a.s(40)
		}
	} else {
		// Favorites header
		favH := a.s(24)
		a.hits = append(a.hits, hitRegion{
			rect:   Rect{Left: bPad, Top: y, Right: bodyW - bPad, Bottom: y + favH},
			kind:   hitToggleFav,
			tip:    "展开/折叠常用高频快捷按钮区",
			inBody: true,
		})
		y += favH + a.s(4)

		if a.state.ShowFavorites {
			cols := int32(2)
			gap := a.s(4)
			cellW := (bodyW - bPad*2 - gap*(cols-1)) / cols
			cellH := a.s(26)
			for i, fav := range FavoriteCommands {
				col := int32(i) % cols
				row := int32(i) / cols
				rx0 := bPad + col*(cellW+gap)
				ry0 := y + row*(cellH+gap)
				a.hits = append(a.hits, hitRegion{
					rect:    Rect{Left: rx0, Top: ry0, Right: rx0 + cellW, Bottom: ry0 + cellH},
					kind:    hitCommand,
					index:   i,
					cmdCode: fav.Code,
					tip:     fav.Code + " - " + fav.Desc,
					inBody:  true,
				})
			}
			rows := (int32(len(FavoriteCommands)) + cols - 1) / cols
			y += rows*(cellH+gap) + a.s(4)
		}

		// 10 GeekLab Collapsible Modules
		catH := a.s(25)
		btnH := a.s(25)
		gap := a.s(2)
		for gi, g := range a.groups {
			a.hits = append(a.hits, hitRegion{
				rect:   Rect{Left: bPad, Top: y, Right: bodyW - bPad, Bottom: y + catH},
				kind:   hitCategory,
				index:  gi,
				tip:    fmt.Sprintf("点击展开/折叠 %s (共%d项)", g.Name, len(g.Commands)),
				inBody: true,
			})
			y += catH + gap
			if g.Expanded {
				for _, cmd := range g.Commands {
					a.hits = append(a.hits, hitRegion{
						rect:    Rect{Left: bPad + a.s(4), Top: y, Right: bodyW - bPad, Bottom: y + btnH},
						kind:    hitCommand,
						cmdCode: cmd.Code,
						tip:     cmd.Code + " - " + cmd.Desc,
						inBody:  true,
					})
					y += btnH + gap
				}
				y += a.s(4)
			}
		}
	}

	a.contentH = y + a.s(8)
	maxScroll := a.contentH - a.bodyRect.Height()
	if maxScroll < 0 {
		maxScroll = 0
	}
	a.scrollY = ClampInt32(a.scrollY, 0, maxScroll)

	// Scrollbar thumb
	if maxScroll > 0 {
		trackH := a.scrollRect.Height()
		thumbH := int32(float64(trackH) * float64(a.bodyRect.Height()) / float64(a.contentH))
		if thumbH < a.s(26) {
			thumbH = a.s(26)
		}
		thumbTop := a.scrollRect.Top + int32(float64(trackH-thumbH)*float64(a.scrollY)/float64(maxScroll))
		a.thumbRect = Rect{
			Left:   a.scrollRect.Left + a.s(1),
			Top:    thumbTop,
			Right:  a.scrollRect.Right - a.s(1),
			Bottom: thumbTop + thumbH,
		}
		a.hits = append(a.hits, hitRegion{
			rect: a.thumbRect,
			kind: hitScrollThumb,
			tip:  "拖动滚动条浏览全部十大模块182项功能",
		})
	} else {
		a.thumbRect = Rect{}
	}

	// Footer quick-action row (3 buttons)
	fTop := bodyBot + a.s(4)
	fBtnH := a.s(24)
	fGap := a.s(4)
	fW := (cw - a.s(12) - fGap*2) / 3
	a.hits = append(a.hits,
		hitRegion{
			rect:    Rect{Left: a.s(6), Top: fTop, Right: a.s(6) + fW, Bottom: fTop + fBtnH},
			kind:    hitFooterSet,
			cmdCode: "HVAI",
			tip:     "打开 GeekLab AI 自然语言智能设计助手 (HVAI)",
		},
		hitRegion{
			rect:    Rect{Left: a.s(6) + fW + fGap, Top: fTop, Right: a.s(6) + fW*2 + fGap, Bottom: fTop + fBtnH},
			kind:    hitFooterStudio,
			cmdCode: "HXSTUDIO",
			tip:     "启动 GeekLab 暖通计算与焓湿图桌面工作站 (HXSTUDIO)",
		},
		hitRegion{
			rect:    Rect{Left: a.s(6) + (fW+fGap)*2, Top: fTop, Right: cw - a.s(6), Bottom: fTop + fBtnH},
			kind:    hitFooterHelp,
			cmdCode: "HVHELP",
			tip:     "打开 GeekLab 离线使用说明书与182项命令检索 (HVHELP)",
		},
	)
}

func pointInRect(x, y int32, r Rect) bool {
	return x >= r.Left && x < r.Right && y >= r.Top && y < r.Bottom
}

func (a *panelApp) hitTest(x, y int32) int {
	for i := len(a.hits) - 1; i >= 0; i-- {
		h := a.hits[i]
		r := h.rect
		if h.inBody {
			if !pointInRect(x, y, a.bodyRect) {
				continue
			}
			r.Top += a.bodyRect.Top - a.scrollY
			r.Bottom += a.bodyRect.Top - a.scrollY
		}
		if pointInRect(x, y, r) {
			return i
		}
	}
	return -1
}

// Drawing helpers (clean RAII GDI wrappers with zero leaks)
func fillSolidRect(hdc uintptr, r Rect, col uint32) {
	br, _, _ := procCreateSolidBrush.Call(uintptr(col))
	wr := winRect{Left: r.Left, Top: r.Top, Right: r.Right, Bottom: r.Bottom}
	procFillRect.Call(hdc, uintptr(unsafe.Pointer(&wr)), br)
	procDeleteObject.Call(br)
}

func frameSolidRect(hdc uintptr, r Rect, col uint32) {
	br, _, _ := procCreateSolidBrush.Call(uintptr(col))
	wr := winRect{Left: r.Left, Top: r.Top, Right: r.Right, Bottom: r.Bottom}
	procFrameRect.Call(hdc, uintptr(unsafe.Pointer(&wr)), br)
	procDeleteObject.Call(br)
}

func drawRoundBox(hdc uintptr, r Rect, fillCol, borderCol uint32, rad int32) {
	br, _, _ := procCreateSolidBrush.Call(uintptr(fillCol))
	pen, _, _ := procCreatePen.Call(psSolid, 1, uintptr(borderCol))
	oldBr, _, _ := procSelectObject.Call(hdc, br)
	oldPen, _, _ := procSelectObject.Call(hdc, pen)
	procRoundRect.Call(hdc, uintptr(r.Left), uintptr(r.Top), uintptr(r.Right), uintptr(r.Bottom), uintptr(rad), uintptr(rad))
	procSelectObject.Call(hdc, oldBr)
	procSelectObject.Call(hdc, oldPen)
	procDeleteObject.Call(br)
	procDeleteObject.Call(pen)
}

func drawTextRect(hdc uintptr, text string, r Rect, font uintptr, col uint32, flags uint32) {
	if text == "" {
		return
	}
	u16, err := syscall.UTF16FromString(text)
	if err != nil || len(u16) == 0 {
		return
	}
	oldFont, _, _ := procSelectObject.Call(hdc, font)
	procSetTextColor.Call(hdc, uintptr(col))
	wr := winRect{Left: r.Left, Top: r.Top, Right: r.Right, Bottom: r.Bottom}
	procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(&u16[0])), uintptr(len(u16)-1), uintptr(unsafe.Pointer(&wr)), uintptr(flags|dtNoPrefix))
	procSelectObject.Call(hdc, oldFont)
}

func (a *panelApp) paint(hdc uintptr, cw, ch int32) {
	if cw <= 0 || ch <= 0 {
		return
	}
	a.buildLayout(cw, ch)
	pal := getThemeColors(a.state.Theme)

	// Double-buffer offscreen DC for 100% flicker-free drawing
	memDC, _, _ := procCreateCompatibleDC.Call(hdc)
	bmp, _, _ := procCreateCompatibleBitmap.Call(hdc, uintptr(cw), uintptr(ch))
	oldBmp, _, _ := procSelectObject.Call(memDC, bmp)
	procSetBkMode.Call(memDC, transparentMode)

	// Full background
	fillSolidRect(memDC, Rect{0, 0, cw, ch}, pal.bg)

	if a.state.Collapsed {
		fillSolidRect(memDC, Rect{0, 0, cw, a.s(36)}, pal.titleBg)
		arrow := "»"
		if a.state.DockMode == DockRight {
			arrow = "«"
		}
		drawTextRect(memDC, arrow, Rect{0, 0, cw, a.s(36)}, a.fontTitle, pal.accent, dtCenter|dtVCenter|dtSingleLine)
		chars := []string{"G", "e", "e", "k", "暖", "通", "社"}
		cy := a.s(46)
		for _, chStr := range chars {
			drawTextRect(memDC, chStr, Rect{0, cy, cw, cy + a.s(20)}, a.fontCat, pal.text, dtCenter|dtVCenter|dtSingleLine)
			cy += a.s(21)
		}
		frameSolidRect(memDC, Rect{0, 0, cw, ch}, pal.accent)
		procBitBlt.Call(hdc, 0, 0, uintptr(cw), uintptr(ch), memDC, 0, 0, srccopy)
		procSelectObject.Call(memDC, oldBmp)
		procDeleteObject.Call(bmp)
		procDeleteDC.Call(memDC)
		return
	}

	titleH := a.s(32)
	stripH := a.s(28)
	searchH := a.s(34)

	// 1. Custom Titlebar (Crisp Monochrome Engineering Header)
	fillSolidRect(memDC, Rect{0, 0, cw, titleH}, pal.titleBg)
	drawTextRect(memDC, "GeekLab 暖通社 v5.0", Rect{a.s(10), 0, cw - a.s(54), titleH}, a.fontTitle, pal.titleFg, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)

	// Titlebar collapse & close buttons
	for idx, h := range a.hits {
		if h.kind == hitCollapse || h.kind == hitClose {
			if idx == a.hoverIdx {
				col := rgb(58, 58, 58)
				fillSolidRect(memDC, h.rect, col)
			}
			lbl := "«"
			if h.kind == hitClose {
				lbl = "×"
			} else if a.state.DockMode == DockRight {
				lbl = "»"
			}
			drawTextRect(memDC, lbl, h.rect, a.fontTitle, pal.titleFg, dtCenter|dtVCenter|dtSingleLine)
		}
	}

	// 2. Control Strip (dock left/right/float, pin, theme, send mode)
	fillSolidRect(memDC, Rect{0, titleH, cw, titleH + stripH}, pal.stripBg)
	activeFg := rgb(255, 255, 255)
	if a.state.Theme == ThemeDark {
		activeFg = rgb(17, 17, 17)
	}
	for idx, h := range a.hits {
		var lbl string
		active := false
		switch h.kind {
		case hitDockLeft:
			lbl = "左靠"
			active = a.state.DockMode == DockLeft
		case hitDockRight:
			lbl = "右靠"
			active = a.state.DockMode == DockRight
		case hitDockFloat:
			lbl = "浮窗"
			active = a.state.DockMode == DockFloat
		case hitPin:
			lbl = "置顶"
			active = a.state.Pinned
		case hitTheme:
			if a.state.Theme == ThemeDark {
				lbl = "白底"
			} else {
				lbl = "墨黑"
			}
		case hitSendMode:
			if a.state.SendMode == SendKeystrokes {
				lbl = "键入"
				active = true
			} else {
				lbl = "直通"
			}
		default:
			continue
		}
		bg := pal.btnBg
		fg := pal.text
		bd := pal.border
		if active {
			bg = pal.btnActive
			fg = activeFg
			bd = pal.btnActive
		} else if idx == a.hoverIdx {
			bg = pal.btnHover
			bd = pal.accent
		}
		drawRoundBox(memDC, h.rect, bg, bd, a.s(2))
		drawTextRect(memDC, lbl, h.rect, a.fontSmall, fg, dtCenter|dtVCenter|dtSingleLine)
	}

	// 3. Search / AI Natural Language Bar frame + clear button
	sbTop := titleH + stripH
	searchBox := Rect{a.s(8), sbTop + a.s(5), cw - a.s(8), sbTop + a.s(27)}
	drawRoundBox(memDC, searchBox, pal.editBg, pal.border, a.s(2))
	for idx, h := range a.hits {
		if h.kind == hitClearSearch {
			if idx == a.hoverIdx {
				fillSolidRect(memDC, Rect{h.rect.Left + 1, h.rect.Top + 1, h.rect.Right - 1, h.rect.Bottom - 1}, pal.catHover)
			}
			drawTextRect(memDC, "×", h.rect, a.fontCat, pal.muted, dtCenter|dtVCenter|dtSingleLine)
		}
	}

	// Separator line below search
	fillSolidRect(memDC, Rect{0, sbTop + searchH - 1, cw, sbTop + searchH}, pal.border)

	// 4. Scrollable Body (clipped strictly to a.bodyRect)
	saved, _, _ := procSaveDC.Call(memDC)
	procIntersectClipRect.Call(memDC, uintptr(a.bodyRect.Left), uintptr(a.bodyRect.Top), uintptr(a.bodyRect.Right), uintptr(a.bodyRect.Bottom))

	q := strings.TrimSpace(a.query)
	if q != "" {
		matches := FilterCatalog(a.groups, q)
		hdrOff := a.s(4)
		if a.aiPlan != nil {
			hdrOff += a.s(70)
		}
		hdrR := Rect{a.s(8), a.bodyRect.Top + hdrOff - a.scrollY, a.bodyRect.Right - a.s(8), a.bodyRect.Top + hdrOff + a.s(20) - a.scrollY}
		drawTextRect(memDC, fmt.Sprintf("命令检索结果 (%d 项)", len(matches)), hdrR, a.fontSmall, pal.muted, dtLeft|dtVCenter|dtSingleLine)
		if len(matches) == 0 && a.aiPlan == nil {
			emptyR := Rect{a.s(8), a.bodyRect.Top + hdrOff + a.s(26) - a.scrollY, a.bodyRect.Right - a.s(8), a.bodyRect.Top + hdrOff + a.s(56) - a.scrollY}
			drawTextRect(memDC, "未匹配到命令，试试如: 底图对比 / 重新编号 / 批量PDF", emptyR, a.fontSmall, pal.muted, dtCenter|dtVCenter|dtSingleLine)
		}
	}

	// Map code->title fast lookup for body rendering
	cmdTitles := make(map[string]string, 240)
	for _, g := range a.groups {
		for _, c := range g.Commands {
			cmdTitles[c.Code] = c.Title
		}
	}
	for _, f := range FavoriteCommands {
		if _, ok := cmdTitles[f.Code]; !ok {
			cmdTitles[f.Code] = f.Title
		}
	}

	for idx, h := range a.hits {
		if !h.inBody {
			continue
		}
		r := Rect{
			Left:   h.rect.Left,
			Top:    h.rect.Top + a.bodyRect.Top - a.scrollY,
			Right:  h.rect.Right,
			Bottom: h.rect.Bottom + a.bodyRect.Top - a.scrollY,
		}
		if r.Bottom < a.bodyRect.Top || r.Top > a.bodyRect.Bottom {
			continue
		}
		hovered := idx == a.hoverIdx
		switch h.kind {
		case hitAIExecute:
			if a.aiPlan != nil {
				bg := pal.catBg
				if hovered {
					bg = pal.btnHover
				}
				drawRoundBox(memDC, r, bg, pal.accent, a.s(2))
				drawTextRect(memDC, fmt.Sprintf("AI 识别: %s (%s)", a.aiPlan.Title, a.aiPlan.Command),
					Rect{r.Left + a.s(7), r.Top + a.s(4), r.Right - a.s(7), r.Top + a.s(22)},
					a.fontCat, pal.accent, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
				drawTextRect(memDC, a.aiPlan.Risk,
					Rect{r.Left + a.s(7), r.Top + a.s(23), r.Right - a.s(64), r.Top + a.s(40)},
					a.fontSmall, pal.muted, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
				drawTextRect(memDC, a.aiPlan.Summary,
					Rect{r.Left + a.s(7), r.Top + a.s(41), r.Right - a.s(64), r.Bottom - a.s(4)},
					a.fontSmall, pal.text, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
				btnR := Rect{r.Right - a.s(58), r.Top + a.s(28), r.Right - a.s(6), r.Bottom - a.s(8)}
				drawRoundBox(memDC, btnR, pal.btnActive, pal.btnActive, a.s(2))
				drawTextRect(memDC, "确认执行", btnR, a.fontSmall, activeFg, dtCenter|dtVCenter|dtSingleLine)
			}

		case hitToggleFav:
			bg := pal.catBg
			if hovered {
				bg = pal.catHover
			}
			drawRoundBox(memDC, r, bg, pal.border, a.s(2))
			caret := "▾"
			if !a.state.ShowFavorites {
				caret = "▸"
			}
			drawTextRect(memDC, caret+" 高频优先推荐 (12)", Rect{r.Left + a.s(6), r.Top, r.Right - a.s(6), r.Bottom}, a.fontCat, pal.text, dtLeft|dtVCenter|dtSingleLine)

		case hitCategory:
			g := a.groups[h.index]
			bg := pal.catBg
			if hovered {
				bg = pal.catHover
			}
			drawRoundBox(memDC, r, bg, pal.border, a.s(2))
			caret := "▸"
			if g.Expanded {
				caret = "▾"
			}
			lbl := fmt.Sprintf("%s %s", caret, g.Name)
			cnt := fmt.Sprintf("%d", len(g.Commands))
			drawTextRect(memDC, lbl, Rect{r.Left + a.s(6), r.Top, r.Right - a.s(26), r.Bottom}, a.fontCat, pal.text, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
			drawTextRect(memDC, cnt, Rect{r.Right - a.s(26), r.Top, r.Right - a.s(6), r.Bottom}, a.fontSmall, pal.muted, dtRight|dtVCenter|dtSingleLine)

		case hitCommand:
			bg := pal.btnBg
			bd := pal.border
			fg := pal.text
			codeFg := pal.badgeFg
			if hovered {
				bg = pal.btnHover
				bd = pal.accent
				if a.state.Theme == ThemeDark {
					fg = rgb(255, 255, 255)
					codeFg = rgb(235, 235, 235)
				} else {
					fg = rgb(0, 0, 0)
					codeFg = rgb(17, 17, 17)
				}
			}
			drawRoundBox(memDC, r, bg, bd, a.s(2))
			// Distinguish compact 2-col favorite buttons vs full-width list items
			if r.Width() < a.s(140) {
				title := FavoriteCommands[h.index].Title
				drawTextRect(memDC, title, Rect{r.Left + a.s(5), r.Top, r.Right - a.s(34), r.Bottom}, a.fontBtn, fg, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
				drawTextRect(memDC, h.cmdCode, Rect{r.Right - a.s(36), r.Top, r.Right - a.s(4), r.Bottom}, a.fontCode, codeFg, dtRight|dtVCenter|dtSingleLine)
			} else {
				title := cmdTitles[h.cmdCode]
				drawTextRect(memDC, title, Rect{r.Left + a.s(8), r.Top, r.Right - a.s(62), r.Bottom}, a.fontBtn, fg, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
				drawTextRect(memDC, h.cmdCode, Rect{r.Right - a.s(62), r.Top, r.Right - a.s(6), r.Bottom}, a.fontCode, codeFg, dtRight|dtVCenter|dtSingleLine)
			}
		}
	}
	procRestoreDC.Call(memDC, saved)

	// 5. Scrollbar
	fillSolidRect(memDC, a.scrollRect, pal.scrollTrk)
	if a.thumbRect.Height() > 0 {
		thCol := pal.scrollThm
		if a.dragScroll {
			thCol = pal.accent
		}
		drawRoundBox(memDC, a.thumbRect, thCol, thCol, a.s(2))
	}

	// 6. Footer (Quick buttons + Live CAD status)
	fTop := a.bodyRect.Bottom
	fillSolidRect(memDC, Rect{0, fTop, cw, ch}, pal.footerBg)
	fillSolidRect(memDC, Rect{0, fTop, cw, fTop + 1}, pal.border)

	for idx, h := range a.hits {
		var lbl string
		switch h.kind {
		case hitFooterSet:
			lbl = "AI助手"
		case hitFooterStudio:
			lbl = "计算工作站"
		case hitFooterHelp:
			lbl = "说明书"
		default:
			continue
		}
		bg := pal.btnBg
		bd := pal.border
		if idx == a.hoverIdx {
			bg = pal.btnHover
			bd = pal.accent
		}
		drawRoundBox(memDC, h.rect, bg, bd, a.s(2))
		drawTextRect(memDC, lbl, h.rect, a.fontSmall, pal.text, dtCenter|dtVCenter|dtSingleLine)
	}

	// Connection dot & status / tooltip line
	stY := fTop + a.s(31)
	dotCol := pal.warnDot
	if a.cad.Hwnd != 0 {
		dotCol = pal.okDot
	}
	dotBr, _, _ := procCreateSolidBrush.Call(uintptr(dotCol))
	dotPen, _, _ := procCreatePen.Call(psSolid, 1, uintptr(dotCol))
	oBr, _, _ := procSelectObject.Call(memDC, dotBr)
	oPn, _, _ := procSelectObject.Call(memDC, dotPen)
	procEllipse.Call(memDC, uintptr(a.s(8)), uintptr(stY+a.s(5)), uintptr(a.s(15)), uintptr(stY+a.s(12)))
	procSelectObject.Call(memDC, oBr)
	procSelectObject.Call(memDC, oPn)
	procDeleteObject.Call(dotBr)
	procDeleteObject.Call(dotPen)

	msg := a.statusText
	if a.hoverIdx >= 0 && a.hoverIdx < len(a.hits) && a.hits[a.hoverIdx].tip != "" {
		msg = a.hits[a.hoverIdx].tip
	} else if msg == "" {
		if a.cad.Hwnd != 0 {
			msg = fmt.Sprintf("已连接 %s | 十大模块 222项就绪", a.cad.Kind)
		} else {
			msg = "等待 CAD 启动 (AutoCAD/中望/浩辰)"
		}
	}
	drawTextRect(memDC, msg, Rect{a.s(20), stY, cw - a.s(6), ch - a.s(2)}, a.fontSmall, pal.muted, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)

	// Outer crisp frame border
	frameSolidRect(memDC, Rect{0, 0, cw, ch}, pal.border)

	// Blit to screen
	procBitBlt.Call(hdc, 0, 0, uintptr(cw), uintptr(ch), memDC, 0, 0, srccopy)
	procSelectObject.Call(memDC, oldBmp)
	procDeleteObject.Call(bmp)
	procDeleteDC.Call(memDC)
}

func (a *panelApp) handleClick(idx int) {
	if idx < 0 || idx >= len(a.hits) {
		return
	}
	h := a.hits[idx]
	switch h.kind {
	case hitTitleDrag:
		// Handled on LButtonDown via WM_NCLBUTTONDOWN HTCAPTION
	case hitClose:
		a.saveState()
		procPostMessageW.Call(a.hwnd, wmClose, 0, 0)
	case hitCollapse:
		a.state.Collapsed = !a.state.Collapsed
		a.saveState()
		a.applyPosition(true)
		var cr winRect
		procGetClientRect.Call(a.hwnd, uintptr(unsafe.Pointer(&cr)))
		a.layoutSearchBox(cr.Right - cr.Left)
		a.invalidate()
	case hitDockLeft:
		a.state.DockMode = DockLeft
		a.state.Collapsed = false
		a.saveState()
		a.applyPosition(true)
		a.invalidate()
	case hitDockRight:
		a.state.DockMode = DockRight
		a.state.Collapsed = false
		a.saveState()
		a.applyPosition(true)
		a.invalidate()
	case hitDockFloat:
		a.state.DockMode = DockFloat
		if cur, ok := getWindowRect(a.hwnd); ok {
			a.state.FloatX = cur.Left
			a.state.FloatY = cur.Top
			a.state.Width = cur.Width()
			a.state.Height = cur.Height()
		}
		a.saveState()
		a.invalidate()
	case hitPin:
		a.state.Pinned = !a.state.Pinned
		a.saveState()
		a.syncWithCAD()
		a.invalidate()
	case hitTheme:
		if a.state.Theme == ThemeDark {
			a.state.Theme = ThemeLight
		} else {
			a.state.Theme = ThemeDark
		}
		a.createFontsAndBrushes()
		a.saveState()
		a.invalidate()
		if a.editHwnd != 0 {
			procInvalidateRect.Call(a.editHwnd, 0, 1)
		}
	case hitSendMode:
		if a.state.SendMode == SendAuto {
			a.state.SendMode = SendKeystrokes
			a.statusText = "投递模式: 纯键入(绕开输入法，兼容全部国产CAD)"
		} else {
			a.state.SendMode = SendAuto
			a.statusText = "投递模式: 自动直通(COPYDATA优先，失败自动键入)"
		}
		a.saveState()
		a.invalidate()
	case hitClearSearch:
		a.query = ""
		if a.editHwnd != 0 {
			empty, _ := syscall.UTF16PtrFromString("")
			procSendMessageW.Call(a.editHwnd, 0x000C, 0, uintptr(unsafe.Pointer(empty))) // WM_SETTEXT
		}
		a.scrollY = 0
		a.invalidate()
	case hitToggleFav:
		a.state.ShowFavorites = !a.state.ShowFavorites
		a.saveState()
		a.invalidate()
	case hitCategory:
		if h.index >= 0 && h.index < len(a.groups) {
			a.groups[h.index].Expanded = !a.groups[h.index].Expanded
			a.invalidate()
		}
	case hitAIExecute:
		cmd := h.cmdCode
		a.query = ""
		a.aiPlan = nil
		if a.editHwnd != 0 {
			empty, _ := syscall.UTF16PtrFromString("")
			procSendMessageW.Call(a.editHwnd, 0x000C, 0, uintptr(unsafe.Pointer(empty)))
		}
		a.scrollY = 0
		a.triggerCommand(cmd)
	case hitCommand, hitFooterStudio, hitFooterSet, hitFooterHelp:
		a.triggerCommand(h.cmdCode)
	}
}

func wndProc(hwnd uintptr, msg uint32, wparam, lparam uintptr) uintptr {
	a := gApp
	if a == nil {
		r, _, _ := procDefWindowProcW.Call(hwnd, uintptr(msg), wparam, lparam)
		return r
	}
	switch msg {
	case wmEraseBkgnd:
		return 1

	case wmGetMinMaxInfo:
		mmi := (*minMaxInfo)(unsafe.Pointer(lparam))
		if a.state.Collapsed {
			mmi.ptMinTrackSize.X = a.s(28)
		} else {
			mmi.ptMinTrackSize.X = a.s(215)
		}
		mmi.ptMinTrackSize.Y = a.s(360)
		return 0

	case wmSize:
		cw := int32(lparam & 0xFFFF)
		a.layoutSearchBox(cw)
		a.invalidate()
		return 0

	case wmDPIChanged:
		newDPI := uint16(wparam & 0xFFFF)
		if newDPI >= 96 {
			a.dpi = float64(newDPI) / 96.0
			a.createFontsAndBrushes()
		}
		rc := (*winRect)(unsafe.Pointer(lparam))
		procSetWindowPos.Call(hwnd, 0, uintptr(rc.Left), uintptr(rc.Top), uintptr(rc.Right-rc.Left), uintptr(rc.Bottom-rc.Top), swpNoZOrder|swpNoActivate)
		a.invalidate()
		return 0

	case wmNCHitTest:
		if a.state.Collapsed {
			return htClient
		}
		x := int32(int16(lparam & 0xFFFF))
		y := int32(int16((lparam >> 16) & 0xFFFF))
		wr, ok := getWindowRect(hwnd)
		if ok {
			b := a.s(5)
			left := x < wr.Left+b
			right := x >= wr.Right-b
			top := y < wr.Top+b
			bottom := y >= wr.Bottom-b
			switch {
			case top && left:
				return htTopLeft
			case top && right:
				return htTopRight
			case bottom && left:
				return htBottomLeft
			case bottom && right:
				return htBottomRight
			case left:
				return htLeft
			case right:
				return htRight
			case top:
				return htTop
			case bottom:
				return htBottom
			}
		}
		return htClient

	case wmPaint:
		var ps paintStruct
		hdc, _, _ := procBeginPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		var cr winRect
		procGetClientRect.Call(hwnd, uintptr(unsafe.Pointer(&cr)))
		a.paint(hdc, cr.Right-cr.Left, cr.Bottom-cr.Top)
		procEndPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		return 0

	case wmCtlColorEdit:
		pal := getThemeColors(a.state.Theme)
		procSetTextColor.Call(wparam, uintptr(pal.editFg))
		procSetBkColor.Call(wparam, uintptr(pal.editBg))
		return a.editBrush

	case wmCommand:
		ctlID := uint16(wparam & 0xFFFF)
		code := uint16((wparam >> 16) & 0xFFFF)
		if ctlID == idSearchEdit && code == enChange {
			a.query = getWindowText(a.editHwnd)
			a.scrollY = 0
			a.invalidate()
			return 0
		}

	case wmMouseWheel:
		delta := int16((wparam >> 16) & 0xFFFF)
		step := a.s(42)
		if delta > 0 {
			a.scrollY -= step
		} else {
			a.scrollY += step
		}
		maxScroll := a.contentH - a.bodyRect.Height()
		if maxScroll < 0 {
			maxScroll = 0
		}
		a.scrollY = ClampInt32(a.scrollY, 0, maxScroll)
		a.invalidate()
		return 0

	case wmMouseMove:
		x := int32(int16(lparam & 0xFFFF))
		y := int32(int16((lparam >> 16) & 0xFFFF))
		if a.dragScroll {
			maxScroll := a.contentH - a.bodyRect.Height()
			trackH := a.scrollRect.Height() - a.thumbRect.Height()
			if maxScroll > 0 && trackH > 0 {
				dy := y - a.dragStartY
				a.scrollY = ClampInt32(a.dragStartSc+int32(float64(dy)*float64(maxScroll)/float64(trackH)), 0, maxScroll)
				a.invalidate()
			}
			return 0
		}
		if !a.tracking {
			tme := trackMouseEventStruct{
				cbSize:    uint32(unsafe.Sizeof(trackMouseEventStruct{})),
				dwFlags:   tmeLeave,
				hwndTrack: hwnd,
			}
			procTrackMouseEvent.Call(uintptr(unsafe.Pointer(&tme)))
			a.tracking = true
		}
		nh := a.hitTest(x, y)
		if nh != a.hoverIdx {
			a.hoverIdx = nh
			a.invalidate()
		}
		return 0

	case wmMouseLeave:
		a.tracking = false
		if a.hoverIdx != -1 {
			a.hoverIdx = -1
			a.invalidate()
		}
		return 0

	case wmSetCursor:
		if uint16(lparam&0xFFFF) == htClient {
			curID := uintptr(idcArrow)
			if a.hoverIdx >= 0 && a.hoverIdx < len(a.hits) && a.hits[a.hoverIdx].kind != hitTitleDrag {
				curID = idcHand
			}
			c, _, _ := procLoadCursorW.Call(0, curID)
			procSetCursor.Call(c)
			return 1
		}

	case wmLButtonDown:
		x := int32(int16(lparam & 0xFFFF))
		y := int32(int16((lparam >> 16) & 0xFFFF))
		idx := a.hitTest(x, y)
		if idx >= 0 && idx < len(a.hits) {
			kind := a.hits[idx].kind
			if kind == hitTitleDrag {
				// Native smooth OS drag!
				procReleaseCapture.Call()
				procSendMessageW.Call(hwnd, wmNCLButtonDown, htCaption, 0)
				return 0
			}
			if kind == hitScrollThumb {
				a.dragScroll = true
				a.dragStartY = y
				a.dragStartSc = a.scrollY
				procSetCapture.Call(hwnd)
				a.invalidate()
				return 0
			}
			a.handleClick(idx)
		}
		return 0

	case wmLButtonUp:
		if a.dragScroll {
			a.dragScroll = false
			procReleaseCapture.Call()
			a.invalidate()
			return 0
		}

	case wmEnterSizeMove:
		a.inSizeMove = true
		return 0

	case wmExitSizeMove:
		a.inSizeMove = false
		if cur, ok := getWindowRect(hwnd); ok {
			if !a.state.Collapsed {
				a.state.Width = cur.Width()
				a.state.Height = cur.Height()
			}
			// Auto-snap to CAD left/right edge when dragged within 28px!
			snapTol := a.s(28)
			if a.cad.Hwnd != 0 && !isWindowIconic(a.cad.Hwnd) {
				if abs32(cur.Left-(a.cad.Rect.Left+a.s(8))) <= snapTol {
					a.state.DockMode = DockLeft
					a.applyPosition(true)
				} else if abs32(cur.Right-(a.cad.Rect.Right-a.s(10))) <= snapTol {
					a.state.DockMode = DockRight
					a.applyPosition(true)
				} else {
					a.state.DockMode = DockFloat
					a.state.FloatX = cur.Left
					a.state.FloatY = cur.Top
				}
			} else {
				a.state.DockMode = DockFloat
				a.state.FloatX = cur.Left
				a.state.FloatY = cur.Top
			}
			a.saveState()
			a.invalidate()
		}
		return 0

	case wmTimer:
		if wparam == idTimerSync {
			a.syncWithCAD()
		}
		return 0

	case wmAppCmdDone:
		a.statusMu.Lock()
		msg := a.pendingMsg
		a.statusMu.Unlock()
		if msg != "" {
			a.statusText = msg
			a.invalidate()
		}
		return 0

	case wmAppShowPanel:
		a.state.Collapsed = false
		a.hiddenByMin = false
		a.hasLastTop = false
		procShowWindow.Call(hwnd, swShow)
		a.syncWithCAD()
		a.applyPosition(true)
		procBringWindowToTop.Call(hwnd)
		a.invalidate()
		return 0

	case wmClose:
		a.saveState()
		procKillTimer.Call(hwnd, idTimerSync)
		procDestroyWindow.Call(hwnd)
		return 0

	case wmDestroy:
		a.destroyFontsAndBrushes()
		procPostQuitMessage.Call(0)
		return 0
	}

	r, _, _ := procDefWindowProcW.Call(hwnd, uintptr(msg), wparam, lparam)
	return r
}

func abs32(v int32) int32 {
	if v < 0 {
		return -v
	}
	return v
}

func runPanelUI(cadAuto bool) {
	hInst, _, _ := procGetModuleHandleW.Call(0)
	clsPtr, _ := syscall.UTF16PtrFromString(panelWindowClass)
	titlePtr, _ := syscall.UTF16PtrFromString(panelWindowTitle)
	cursor, _, _ := procLoadCursorW.Call(0, idcArrow)

	app := &panelApp{
		hInst:     hInst,
		cadAuto:   cadAuto,
		startedAt: time.Now(),
		state:     LoadPanelState(""),
		groups:    DefaultCatalog(),
		dpi:       1.0,
		hoverIdx:  -1,
	}
	gApp = app

	wc := wndClassExW{
		cbSize:        uint32(unsafe.Sizeof(wndClassExW{})),
		style:         csHRedraw | csVRedraw,
		lpfnWndProc:   syscall.NewCallback(wndProc),
		hInstance:     hInst,
		hCursor:       cursor,
		lpszClassName: clsPtr,
	}
	procRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc)))

	// Detect initial CAD window & compute initial docked/floating position
	cads := FindCADWindows(0)
	if len(cads) > 0 {
		app.cad = cads[0]
		app.lastCADRc = cads[0].Rect
		app.seenCAD = true
	}
	work := GetWorkAreaForWindow(app.cad.Hwnd)
	initRect := ComputeDockedRect(app.cad.Rect, work, app.state, 1.0)

	hwnd, _, _ := procCreateWindowExW.Call(
		wsExToolWindow|wsExTopMost,
		uintptr(unsafe.Pointer(clsPtr)),
		uintptr(unsafe.Pointer(titlePtr)),
		wsPopup|wsVisible|wsClipChild|wsThickFrame,
		uintptr(initRect.Left),
		uintptr(initRect.Top),
		uintptr(initRect.Width()),
		uintptr(initRect.Height()),
		0, 0, hInst, 0,
	)
	if hwnd == 0 {
		return
	}
	app.hwnd = hwnd
	app.dpi = getWindowDPIScale(hwnd)
	app.createFontsAndBrushes()

	// Create native Win32 EDIT search box
	editCls, _ := syscall.UTF16PtrFromString("EDIT")
	emptyStr, _ := syscall.UTF16PtrFromString("")
	editHwnd, _, _ := procCreateWindowExW.Call(
		0,
		uintptr(unsafe.Pointer(editCls)),
		uintptr(unsafe.Pointer(emptyStr)),
		wsChild|wsVisible|esAutoHScroll,
		10, 66, 210, 20,
		hwnd, idSearchEdit, hInst, 0,
	)
	app.editHwnd = editHwnd
	if editHwnd != 0 {
		procSendMessageW.Call(editHwnd, wmSetFont, app.fontBtn, 1)
		cue, _ := syscall.UTF16PtrFromString("搜命令或说需求 (如: 重新编号/办公室面积/PDF)...")
		procSendMessageW.Call(editHwnd, emSetCueBanner, 1, uintptr(unsafe.Pointer(cue)))
	}

	app.applyPosition(true)
	var cr winRect
	procGetClientRect.Call(hwnd, uintptr(unsafe.Pointer(&cr)))
	app.layoutSearchBox(cr.Right - cr.Left)
	procShowWindow.Call(hwnd, swShowNoActivate)
	app.invalidate()

	// 500ms calm CAD-tracking timer (static EnumWindows callback, zero allocations/storms)
	procSetTimer.Call(hwnd, idTimerSync, 500, 0)

	// Standard Win32 message loop (locked to main OS thread via runtime.LockOSThread)
	var m winMsg
	for {
		ret, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(ret) <= 0 {
			break
		}
		procTranslateMessage.Call(uintptr(unsafe.Pointer(&m)))
		procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}
}
