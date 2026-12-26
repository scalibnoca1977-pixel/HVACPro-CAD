//go:build windows

package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
	"unsafe"
)

const (
	panelWindowClass = "GeekLabHVACPanelClass"
	panelWindowTitle = "GeekLab 暖通社 v8.0"

	idSearchEdit = 1001
	idTimerSync  = 2001

	wmAppAIRefresh = 0x8000 + 12
	wmAppThemeSync = 0x8000 + 13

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
	wmKeyDown       = 0x0100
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

	idcArrow = 32512
	idcHand  = 32649

	dtLeft        = 0x00000000
	dtCenter      = 0x00000001
	dtRight       = 0x00000002
	dtVCenter     = 0x00000004
	dtWordBreak   = 0x00000010
	dtSingleLine  = 0x00000020
	dtCalcRect    = 0x00000400
	dtNoPrefix    = 0x00000800
	dtEditControl = 0x00002000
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
	bg          uint32
	titleBg     uint32
	titleFg     uint32
	stripBg     uint32
	cardBg      uint32
	catBg       uint32
	catHover    uint32
	btnBg       uint32
	btnHover    uint32
	btnActive   uint32
	activeFg    uint32
	segTrack    uint32
	segSelected uint32
	editBg      uint32
	editFg      uint32
	border      uint32
	hairline    uint32
	text        uint32
	muted       uint32
	accent      uint32
	accentFill  uint32
	accentText  uint32
	prominentFg uint32
	badgeFg     uint32
	footerBg    uint32
	okDot       uint32
	okText      uint32
	warnDot     uint32
	errFg       uint32
	scrollTrk   uint32
	scrollThm   uint32
}

func rgb(r, g, b uint8) uint32 {
	return uint32(r) | (uint32(g) << 8) | (uint32(b) << 16)
}

func getThemeColors(theme string) colorPalette {
	p := GetAppleHIGPalette(theme)
	return colorPalette{
		bg:          p.BgGrouped.Win32COLORREF(),
		titleBg:     p.ChromeBg.Win32COLORREF(),
		titleFg:     p.Label.Win32COLORREF(),
		stripBg:     p.ChromeBg.Win32COLORREF(),
		cardBg:      p.CardBg.Win32COLORREF(),
		catBg:       p.CardBg.Win32COLORREF(),
		catHover:    p.ControlHover.Win32COLORREF(),
		btnBg:       p.ControlBg.Win32COLORREF(),
		btnHover:    p.ControlHover.Win32COLORREF(),
		btnActive:   p.TintedBg.Win32COLORREF(),
		activeFg:    p.AccentText.Win32COLORREF(),
		segTrack:    p.SegTrack.Win32COLORREF(),
		segSelected: p.SegSelected.Win32COLORREF(),
		editBg:      p.EditBg.Win32COLORREF(),
		editFg:      p.Label.Win32COLORREF(),
		border:      p.Separator.Win32COLORREF(),
		hairline:    p.Hairline.Win32COLORREF(),
		text:        p.Label.Win32COLORREF(),
		muted:       p.Label2.Win32COLORREF(),
		accent:      p.Accent.Win32COLORREF(),
		accentFill:  p.AccentFill.Win32COLORREF(),
		accentText:  p.AccentText.Win32COLORREF(),
		prominentFg: p.ProminentFg.Win32COLORREF(),
		badgeFg:     p.AccentText.Win32COLORREF(),
		footerBg:    p.ChromeBg.Win32COLORREF(),
		okDot:       p.GreenDot.Win32COLORREF(),
		okText:      p.GreenText.Win32COLORREF(),
		warnDot:     p.WarnDot.Win32COLORREF(),
		errFg:       p.RedText.Win32COLORREF(),
		scrollTrk:   p.ScrollTrack.Win32COLORREF(),
		scrollThm:   p.ScrollThumb.Win32COLORREF(),
	}
}

type hitKind int

const (
	hitNone hitKind = iota
	hitTitleDrag
	hitCollapse
	hitClose
	hitTabAI
	hitTabTools
	hitDockLeft
	hitDockRight
	hitDockFloat
	hitPin
	hitTheme
	hitSendMode
	hitClearSearch
	hitSendPrompt
	hitAIScan
	hitAIKeyHint
	hitAIClear
	hitToggleFav
	hitCategory
	hitCommand
	hitFooterHub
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

type winCADExecutor struct {
	app *panelApp
}

func (w *winCADExecutor) Dispatch(cmd string) error {
	cadSnap := w.app.getCADSnapshot()
	modeSnap := w.app.state.SendMode
	_, err := DispatchCADCommand(cadSnap, cmd, modeSnap)
	return err
}

func (w *winCADExecutor) TempDir() string {
	return os.TempDir()
}

func (w *winCADExecutor) PollTimeout() time.Duration {
	return 12 * time.Second
}

func (w *winCADExecutor) LibraryIndexPath() string {
	return w.app.findSiblingAsset("library/utf8/block_index.csv", "library/block_index.csv")
}

type panelApp struct {
	hwnd        uintptr
	editHwnd    uintptr
	hInst       uintptr
	cadAuto     bool
	startedAt   time.Time
	seenCAD     bool
	hiddenByMin bool

	// Anti-freeze & concurrency guards
	inSync      bool
	inSizeMove  bool
	hasLastTop  bool
	lastWantTop bool
	cmdBusy     atomic.Bool
	aiBusy      atomic.Bool
	statusMu    sync.Mutex
	pendingMsg  string
	cadMu       sync.RWMutex

	state  PanelState
	groups []CategoryGroup
	query  string
	aiPlan *AIPlan
	dpi    float64

	// DeepSeek AI Terminal & Studio Sync Bridge
	dsSession  *DeepSeekSession
	aiMu       sync.Mutex
	aiEvents   []AgentEvent
	bridge     *PanelBridge
	syncThemeQ string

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

func (a *panelApp) getCADSnapshot() CADWindow {
	a.cadMu.RLock()
	defer a.cadMu.RUnlock()
	return a.cad
}

func (a *panelApp) appendAIEvent(ev AgentEvent) {
	a.aiMu.Lock()
	a.aiEvents = append(a.aiEvents, ev)
	if len(a.aiEvents) > 120 {
		a.aiEvents = a.aiEvents[len(a.aiEvents)-120:]
	}
	a.aiMu.Unlock()
	if a.hwnd != 0 {
		procPostMessageW.Call(a.hwnd, wmAppAIRefresh, 0, 0)
	}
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
	a.fontTitle = makeFont(13, 600, yahei)
	a.fontCat = makeFont(12, 600, yahei)
	a.fontBtn = makeFont(12, 400, yahei)
	a.fontCode = makeFont(11, 500, consolas)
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

func (a *panelApp) updateEditCue() {
	if a.editHwnd == 0 {
		return
	}
	var txt string
	if a.state.ActiveTab == TabAI {
		txt = "输入画图需求或 /key sk-... /scan (回车发送)..."
	} else {
		txt = "搜索 227 项命令 (如: 冷机 / 底图对比 / PDF)..."
	}
	cue, _ := syscall.UTF16PtrFromString(txt)
	procSendMessageW.Call(a.editHwnd, emSetCueBanner, 1, uintptr(unsafe.Pointer(cue)))
}

func (a *panelApp) layoutSearchBox(cw, ch int32) {
	if a.editHwnd == 0 {
		return
	}
	if a.state.Collapsed {
		procShowWindow.Call(a.editHwnd, swHide)
		return
	}
	procShowWindow.Call(a.editHwnd, swShow)
	pad := a.s(8)
	if a.state.ActiveTab == TabAI {
		// Claude-Code style bottom docked prompt bar above footer!
		footerH := a.s(54)
		promptH := a.s(36)
		promptTop := ch - footerH - promptH
		sendW := a.s(44)
		chevW := a.s(18)
		editX := pad + chevW
		editW := cw - pad*2 - chevW - sendW - a.s(6)
		if editW < a.s(60) {
			editW = a.s(60)
		}
		procMoveWindow.Call(a.editHwnd, uintptr(editX), uintptr(promptTop+a.s(9)), uintptr(editW), uintptr(a.s(19)), 1)
		return
	}
	// Tools tab: top search bar below tabs + control strip
	top := a.s(34 + 30 + 26 + 5)
	clearW := a.s(22)
	editW := cw - pad*2 - clearW - a.s(6)
	if editW < a.s(60) {
		editW = a.s(60)
	}
	procMoveWindow.Call(a.editHwnd, uintptr(pad+a.s(5)), uintptr(top+a.s(4)), uintptr(editW), uintptr(a.s(18)), 1)
}

func (a *panelApp) applyPosition(force bool) {
	cadSnap := a.getCADSnapshot()
	work := GetWorkAreaForWindow(cadSnap.Hwnd)
	if cadSnap.Hwnd == 0 {
		work = GetWorkAreaForWindow(a.hwnd)
	}
	target := ComputeDockedRect(cadSnap.Rect, work, a.state, a.dpi)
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

func (a *panelApp) syncSharedState() {
	if a.bridge == nil {
		return
	}
	cadSnap := a.getCADSnapshot()
	a.bridge.UpdateState(func(s *SharedUIState) {
		s.Theme = a.state.Theme
		s.CADConnected = cadSnap.Hwnd != 0
		s.CADTitle = cadSnap.Title
		if a.dsSession != nil {
			s.DeepSeekReady = strings.TrimSpace(a.dsSession.Config.APIKey) != ""
			s.DeepSeekModel = a.dsSession.Config.Model
		}
	})
}

func (a *panelApp) syncWithCAD() {
	if a.inSync || a.inSizeMove {
		return
	}
	a.inSync = true
	defer func() { a.inSync = false }()

	// Poll for CAD command-line DSDRAW takeover requests (%TEMP%\geeklab_ai_req.json)
	if req := PollCADTakeoverRequest(os.TempDir()); req != nil {
		a.state.ActiveTab = TabAI
		a.state.Collapsed = false
		var cr winRect
		procGetClientRect.Call(a.hwnd, uintptr(unsafe.Pointer(&cr)))
		a.layoutSearchBox(cr.Right-cr.Left, cr.Bottom-cr.Top)
		a.updateEditCue()
		a.runDeepSeekPromptAsync(req.Prompt, true)
	}

	cads := FindCADWindows(a.hwnd)
	fg, _, _ := procGetForegroundWindow.Call()

	curCAD := a.getCADSnapshot()
	var chosen CADWindow
	for _, c := range cads {
		if c.Hwnd == fg {
			chosen = c
			break
		}
	}
	if chosen.Hwnd == 0 && curCAD.Hwnd != 0 {
		for _, c := range cads {
			if c.Hwnd == curCAD.Hwnd {
				chosen = c
				break
			}
		}
	}
	if chosen.Hwnd == 0 && len(cads) > 0 {
		chosen = cads[0]
	}

	changed := chosen.Hwnd != curCAD.Hwnd || chosen.Title != curCAD.Title
	a.cadMu.Lock()
	a.cad = chosen
	a.cadMu.Unlock()

	if changed {
		a.syncSharedState()
	}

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
		if !iconic && a.state.DockMode != DockFloat && chosen.Rect != a.lastCADRc {
			a.lastCADRc = chosen.Rect
			a.applyPosition(false)
		}
	} else if a.cadAuto && a.seenCAD {
		procPostMessageW.Call(a.hwnd, wmClose, 0, 0)
		return
	}

	wantTop := a.state.Pinned
	if !wantTop && fg != 0 {
		if fg == a.hwnd || fg == a.editHwnd || fg == chosen.Hwnd {
			wantTop = true
		} else if chosen.PID != 0 && getWindowPID(fg) == chosen.PID {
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
	a.syncSharedState()
}

func (a *panelApp) postStatusAsync(msg string) {
	a.statusMu.Lock()
	a.pendingMsg = msg
	a.statusMu.Unlock()
	if a.hwnd != 0 {
		procPostMessageW.Call(a.hwnd, wmAppCmdDone, 0, 0)
	}
}

func (a *panelApp) runDeepSeekPromptAsync(prompt string, echoToCAD bool) {
	p := strings.TrimSpace(prompt)
	if p == "" {
		return
	}
	if !a.aiBusy.CompareAndSwap(false, true) {
		a.postStatusAsync("DeepSeek 正在执行上一条任务，请稍候...")
		return
	}
	a.postStatusAsync("DeepSeek 正在处理: " + p)

	go func() {
		defer a.aiBusy.Store(false)
		ctx, cancel := context.WithTimeout(context.Background(), 120*time.Second)
		defer cancel()

		var exec CADExecutor
		if a.getCADSnapshot().Hwnd != 0 {
			exec = &winCADExecutor{app: a}
		}

		reply, _, err := a.dsSession.RunDeepSeekCADAgent(ctx, p, exec, func(ev AgentEvent) {
			a.appendAIEvent(ev)
		})
		a.syncSharedState()
		if err != nil {
			a.postStatusAsync("DeepSeek 执行异常: " + err.Error())
			return
		}
		if echoToCAD && exec != nil && strings.TrimSpace(reply) != "" {
			_ = exec.Dispatch("HVAIECHO")
		}
		a.postStatusAsync("DeepSeek 任务已完成")
	}()
}

func (a *panelApp) submitAIPrompt() {
	txt := strings.TrimSpace(getWindowText(a.editHwnd))
	if txt == "" {
		return
	}
	empty, _ := syscall.UTF16PtrFromString("")
	procSendMessageW.Call(a.editHwnd, 0x000C, 0, uintptr(unsafe.Pointer(empty)))
	a.query = ""
	a.runDeepSeekPromptAsync(txt, false)
}

func (a *panelApp) launchLinkedStudio() {
	// Persist latest theme & bridge port BEFORE launching Studio so UI is 100% synchronized!
	a.syncSharedState()
	if exe := a.findSiblingAsset("studio/HVACPro_Studio_x64.exe", "studio/HVACPro_Studio_x86.exe"); exe != "" {
		launchExternalFile(exe)
		a.statusText = "已启动联动图表工作站 (主题与 CAD 插入桥已同步)"
		a.invalidate()
		return
	}
	a.triggerCommand("HXSTUDIO")
}

func (a *panelApp) triggerCommand(code string) {
	if code == "HXSTUDIO" {
		a.launchLinkedStudio()
		return
	}
	cadSnap := a.getCADSnapshot()
	if cadSnap.Hwnd == 0 {
		if code == "HVHELP" {
			if doc := a.findSiblingAsset("docs/HVACPro_Manual.html", "../../使用说明书_离线网页版.html"); doc != "" {
				launchExternalFile(doc)
				a.statusText = "已打开离线使用说明书"
				a.invalidate()
				return
			}
		}
	}
	if !a.cmdBusy.CompareAndSwap(false, true) {
		a.statusText = "正在向 CAD 投递上一条命令，请稍候..."
		a.invalidate()
		return
	}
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

func measureWrappedHeight(hdc uintptr, text string, width int32, font uintptr) int32 {
	if text == "" || width <= 16 {
		return 16
	}
	u16, err := syscall.UTF16FromString(text)
	if err != nil || len(u16) == 0 {
		return 16
	}
	oldFont, _, _ := procSelectObject.Call(hdc, font)
	wr := winRect{Left: 0, Top: 0, Right: width, Bottom: 0}
	procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(&u16[0])), uintptr(len(u16)-1),
		uintptr(unsafe.Pointer(&wr)), uintptr(dtLeft|dtWordBreak|dtEditControl|dtNoPrefix|dtCalcRect))
	procSelectObject.Call(hdc, oldFont)
	h := wr.Bottom - wr.Top
	if h < 16 {
		h = 16
	}
	return h
}

func (a *panelApp) buildLayout(hdc uintptr, cw, ch int32) {
	a.hits = a.hits[:0]

	if a.state.Collapsed {
		a.hits = append(a.hits,
			hitRegion{rect: Rect{0, 0, cw, a.s(36)}, kind: hitCollapse, tip: "展开 GeekLab 暖通社侧边拖窗"},
			hitRegion{rect: Rect{0, a.s(36), cw, ch}, kind: hitCollapse, tip: "点击展开 GeekLab 暖通社面板"},
		)
		return
	}

	titleH := a.s(34)
	tabH := a.s(30)
	stripH := a.s(26)
	footerH := a.s(54)

	// 1. Titlebar buttons
	btnW := a.s(28)
	a.hits = append(a.hits,
		hitRegion{rect: Rect{cw - btnW, 0, cw, titleH}, kind: hitClose, tip: "关闭拖窗 (CAD输入 HVPANEL 可随时重新打开)"},
		hitRegion{rect: Rect{cw - btnW*2, 0, cw - btnW, titleH}, kind: hitCollapse, tip: "收起为极窄边栏"},
		hitRegion{rect: Rect{0, 0, cw - btnW*2, titleH}, kind: hitTitleDrag, tip: "拖动到任意位置 (靠近 CAD 边缘自动吸附)"},
	)

	// 2. Apple HIG Segmented Control: [DeepSeek AI 终端 | 暖通工具箱 (227)]
	tabTop := titleH
	tabBot := titleH + tabH
	segPad := a.s(8)
	segW := cw - segPad*2
	halfW := segW / 2
	a.hits = append(a.hits,
		hitRegion{rect: Rect{segPad + a.s(2), tabTop + a.s(4), segPad + halfW - a.s(1), tabBot - a.s(4)}, kind: hitTabAI, tip: "Apple HIG 风格 DeepSeek 双向读图与 CAD 画图终端"},
		hitRegion{rect: Rect{segPad + halfW + a.s(1), tabTop + a.s(4), cw - segPad - a.s(2), tabBot - a.s(4)}, kind: hitTabTools, tip: "浏览并检索 GeekLab 十大模块 227 项专业命令"},
	)

	// 3. Control Strip: [左] [右] [浮] [顶] [浅色/深色] [通/键]
	stripTop := tabBot
	stripBot := tabBot + stripH
	pad := a.s(8)
	pills := []struct {
		kind hitKind
		tip  string
	}{
		{hitDockLeft, "停靠吸附到 CAD 左侧"},
		{hitDockRight, "停靠吸附到 CAD 右侧"},
		{hitDockFloat, "自由浮动拖窗"},
		{hitPin, "全局置顶 / 仅随 CAD 前置"},
		{hitTheme, "切换 Apple HIG 浅色 / 深色外观 (与图表工作站实时联动)"},
		{hitSendMode, "切换命令投递方式: 自动直通 / 键入"},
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
			rect: Rect{x0, stripTop + a.s(3), x1, stripBot - a.s(3)},
			kind: p.kind,
			tip:  p.tip,
		})
	}

	sbW := a.s(7)

	if a.state.ActiveTab == TabAI {
		// AI Quick Action Bar below strip: [读图 /scan] [配密钥 /key] [清空]
		aiBarH := a.s(28)
		aiBarTop := stripBot
		aiBarBot := aiBarTop + aiBarH
		qGap := a.s(4)
		qW := (cw - pad*2 - qGap*2) / 3
		a.hits = append(a.hits,
			hitRegion{rect: Rect{pad, aiBarTop + a.s(3), pad + qW, aiBarBot - a.s(3)}, kind: hitAIScan, tip: "立即扫描当前 CAD 图纸并读取图层/文字/房间上下文 (/scan)"},
			hitRegion{rect: Rect{pad + qW + qGap, aiBarTop + a.s(3), pad + qW*2 + qGap, aiBarBot - a.s(3)}, kind: hitAIKeyHint, tip: "在下方输入框填入 /key sk-你的DeepSeek密钥"},
			hitRegion{rect: Rect{pad + (qW+qGap)*2, aiBarTop + a.s(3), cw - pad, aiBarBot - a.s(3)}, kind: hitAIClear, tip: "清空终端会话记录 (/clear)"},
		)

		promptH := a.s(36)
		bodyTop := aiBarBot
		bodyBot := ch - footerH - promptH
		if bodyBot < bodyTop+a.s(60) {
			bodyBot = bodyTop + a.s(60)
		}
		a.bodyRect = Rect{0, bodyTop, cw - sbW, bodyBot}
		a.scrollRect = Rect{cw - sbW, bodyTop, cw, bodyBot}

		// Prompt Send Button
		sendW := a.s(44)
		a.hits = append(a.hits, hitRegion{
			rect: Rect{cw - pad - sendW, bodyBot + a.s(5), cw - pad, bodyBot + promptH - a.s(5)},
			kind: hitSendPrompt,
			tip:  "发送指令给 DeepSeek (或直接按 Enter 回车)",
		})

		// Measure total AI terminal height
		a.aiMu.Lock()
		evCopy := append([]AgentEvent(nil), a.aiEvents...)
		a.aiMu.Unlock()

		y := a.s(8)
		txtW := a.bodyRect.Width() - a.s(24)
		for _, ev := range evCopy {
			hTitle := a.s(18)
			hBody := measureWrappedHeight(hdc, ev.Body, txtW, a.fontSmall)
			y += hTitle + hBody + a.s(12)
		}
		a.contentH = y + a.s(12)
	} else {
		// Tools Tab: top search bar + favorites + 10 collapsible modules
		searchH := a.s(34)
		clearW := a.s(22)
		a.hits = append(a.hits, hitRegion{
			rect: Rect{cw - a.s(8) - clearW, stripBot + a.s(5), cw - a.s(8), stripBot + a.s(27)},
			kind: hitClearSearch,
			tip:  "清空搜索框",
		})
		bodyTop := stripBot + searchH
		bodyBot := ch - footerH
		if bodyBot < bodyTop+a.s(40) {
			bodyBot = bodyTop + a.s(40)
		}
		a.bodyRect = Rect{0, bodyTop, cw - sbW, bodyBot}
		a.scrollRect = Rect{cw - sbW, bodyTop, cw, bodyBot}

		y := a.s(6)
		bodyW := a.bodyRect.Width()
		bPad := a.s(7)
		q := strings.TrimSpace(a.query)
		a.aiPlan = nil
		if q != "" {
			a.aiPlan = ParseNaturalIntent(q)
			if a.aiPlan != nil {
				cardH := a.s(62)
				a.hits = append(a.hits, hitRegion{
					rect:    Rect{bPad, y, bodyW - bPad, y + cardH},
					kind:    hitAIExecute,
					cmdCode: a.aiPlan.Command,
					tip:     fmt.Sprintf("执行匹配方案: %s (%s)", a.aiPlan.Title, a.aiPlan.Command),
					inBody:  true,
				})
				y += cardH + a.s(6)
			}
			matches := FilterCatalog(a.groups, q)
			y += a.s(22)
			rowH := a.s(27)
			gap := a.s(3)
			for _, item := range matches {
				a.hits = append(a.hits, hitRegion{
					rect:    Rect{bPad, y, bodyW - bPad, y + rowH},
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
			favH := a.s(24)
			a.hits = append(a.hits, hitRegion{
				rect:   Rect{bPad, y, bodyW - bPad, y + favH},
				kind:   hitToggleFav,
				tip:    "展开/折叠常用快捷命令",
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
						rect:    Rect{rx0, ry0, rx0 + cellW, ry0 + cellH},
						kind:    hitCommand,
						index:   i,
						cmdCode: fav.Code,
						tip:     fav.Code + " - " + fav.Desc,
						inBody:  true,
					})
				}
				rows := (int32(len(FavoriteCommands)) + cols - 1) / cols
				y += rows*(cellH+gap) + a.s(6)
			}
			catH := a.s(26)
			btnH := a.s(25)
			gap := a.s(2)
			for gi, g := range a.groups {
				a.hits = append(a.hits, hitRegion{
					rect:   Rect{bPad, y, bodyW - bPad, y + catH},
					kind:   hitCategory,
					index:  gi,
					tip:    fmt.Sprintf("展开/折叠 %s (共%d项)", g.Name, len(g.Commands)),
					inBody: true,
				})
				y += catH + gap
				if g.Expanded {
					for _, cmd := range g.Commands {
						a.hits = append(a.hits, hitRegion{
							rect:    Rect{bPad + a.s(4), y, bodyW - bPad, y + btnH},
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
	}

	maxScroll := a.contentH - a.bodyRect.Height()
	if maxScroll < 0 {
		maxScroll = 0
	}
	a.scrollY = ClampInt32(a.scrollY, 0, maxScroll)

	if maxScroll > 0 {
		trackH := a.scrollRect.Height()
		thumbH := int32(float64(trackH) * float64(a.bodyRect.Height()) / float64(a.contentH))
		if thumbH < a.s(26) {
			thumbH = a.s(26)
		}
		thumbTop := a.scrollRect.Top + int32(float64(trackH-thumbH)*float64(a.scrollY)/float64(maxScroll))
		a.thumbRect = Rect{a.scrollRect.Left + a.s(1), thumbTop, a.scrollRect.Right - a.s(1), thumbTop + thumbH}
		a.hits = append(a.hits, hitRegion{rect: a.thumbRect, kind: hitScrollThumb, tip: "拖动滚动条"})
	} else {
		a.thumbRect = Rect{}
	}

	// Footer quick-action row (4 buttons: Claude Code Hub, Linked Studio, 712 Blocks, Manual)
	fTop := ch - footerH + a.s(5)
	fBtnH := a.s(24)
	fGap := a.s(4)
	fW := (cw - a.s(12) - fGap*3) / 4
	a.hits = append(a.hits,
		hitRegion{rect: Rect{a.s(6), fTop, a.s(6) + fW, fTop + fBtnH}, kind: hitFooterHub, cmdCode: "DSCFG", tip: "打开 GeekLab v8.0 Claude Code 宽屏桌面中心（MCP/DeepSeek专家库/712原厂图库/Excel/反馈）"},
		hitRegion{rect: Rect{a.s(6) + (fW + fGap), fTop, a.s(6) + fW*2 + fGap, fTop + fBtnH}, kind: hitFooterStudio, cmdCode: "HXSTUDIO", tip: "打开视觉联动焓湿图/压焓图工作站 (支持一键插回 CAD)"},
		hitRegion{rect: Rect{a.s(6) + (fW+fGap)*2, fTop, a.s(6) + fW*3 + fGap*2, fTop + fBtnH}, kind: hitFooterSet, cmdCode: "HVBLK", tip: "打开 712 份原厂与国标 R2000 暖通共享图库 (HVBLK)"},
		hitRegion{rect: Rect{a.s(6) + (fW+fGap)*3, fTop, cw - a.s(6), fTop + fBtnH}, kind: hitFooterHelp, cmdCode: "HVHELP", tip: "打开离线使用说明书与作者彭工微信交流 (HVHELP)"},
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

func drawDot(hdc uintptr, cx, cy, r int32, col uint32) {
	br, _, _ := procCreateSolidBrush.Call(uintptr(col))
	pen, _, _ := procCreatePen.Call(psSolid, 1, uintptr(col))
	oBr, _, _ := procSelectObject.Call(hdc, br)
	oPn, _, _ := procSelectObject.Call(hdc, pen)
	procEllipse.Call(hdc, uintptr(cx-r), uintptr(cy-r), uintptr(cx+r), uintptr(cy+r))
	procSelectObject.Call(hdc, oBr)
	procSelectObject.Call(hdc, oPn)
	procDeleteObject.Call(br)
	procDeleteObject.Call(pen)
}

func (a *panelApp) paint(hdc uintptr, cw, ch int32) {
	if cw <= 0 || ch <= 0 {
		return
	}
	pal := getThemeColors(a.state.Theme)

	memDC, _, _ := procCreateCompatibleDC.Call(hdc)
	bmp, _, _ := procCreateCompatibleBitmap.Call(hdc, uintptr(cw), uintptr(ch))
	oldBmp, _, _ := procSelectObject.Call(memDC, bmp)
	procSetBkMode.Call(memDC, transparentMode)

	a.buildLayout(memDC, cw, ch)
	fillSolidRect(memDC, Rect{0, 0, cw, ch}, pal.bg)

	if a.state.Collapsed {
		fillSolidRect(memDC, Rect{0, 0, cw, a.s(36)}, pal.titleBg)
		arrow := "»"
		if a.state.DockMode == DockRight {
			arrow = "«"
		}
		drawTextRect(memDC, arrow, Rect{0, 0, cw, a.s(36)}, a.fontTitle, pal.accent, dtCenter|dtVCenter|dtSingleLine)
		chars := []string{"G", "e", "e", "k", "暖", "通", "社"}
		cy := a.s(48)
		for _, chStr := range chars {
			drawTextRect(memDC, chStr, Rect{0, cy, cw, cy + a.s(20)}, a.fontCat, pal.text, dtCenter|dtVCenter|dtSingleLine)
			cy += a.s(22)
		}
		frameSolidRect(memDC, Rect{0, 0, cw, ch}, pal.border)
		procBitBlt.Call(hdc, 0, 0, uintptr(cw), uintptr(ch), memDC, 0, 0, srccopy)
		procSelectObject.Call(memDC, oldBmp)
		procDeleteObject.Call(bmp)
		procDeleteDC.Call(memDC)
		return
	}

	titleH := a.s(34)
	tabH := a.s(30)
	stripH := a.s(26)
	footerH := a.s(54)

	// 1. Apple HIG Translucent-Style Titlebar (crisp label, subtle v8.0 capsule, circular hover buttons)
	fillSolidRect(memDC, Rect{0, 0, cw, titleH}, pal.titleBg)
	drawDot(memDC, a.s(14), titleH/2, a.s(4), pal.accent)
	drawTextRect(memDC, "GeekLab 暖通社", Rect{a.s(24), 0, cw - a.s(106), titleH}, a.fontTitle, pal.titleFg, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
	verRc := Rect{cw - a.s(98), a.s(8), cw - a.s(62), titleH - a.s(8)}
	drawRoundBox(memDC, verRc, pal.segTrack, pal.hairline, a.s(9))
	drawTextRect(memDC, "v8.0", verRc, a.fontCode, pal.muted, dtCenter|dtVCenter|dtSingleLine)

	for idx, h := range a.hits {
		if h.kind == hitCollapse || h.kind == hitClose {
			if idx == a.hoverIdx {
				drawRoundBox(memDC, Rect{h.rect.Left + a.s(3), h.rect.Top + a.s(5), h.rect.Right - a.s(3), h.rect.Bottom - a.s(5)}, pal.btnHover, pal.hairline, a.s(12))
			}
			lbl := "«"
			if h.kind == hitClose {
				lbl = "×"
			} else if a.state.DockMode == DockRight {
				lbl = "»"
			}
			drawTextRect(memDC, lbl, h.rect, a.fontTitle, pal.muted, dtCenter|dtVCenter|dtSingleLine)
		}
	}

	// 2. Genuine Apple HIG Segmented Control (rounded track + concentric elevated pill thumb)
	tabTop := titleH
	tabBot := titleH + tabH
	fillSolidRect(memDC, Rect{0, tabTop, cw, tabBot}, pal.titleBg)
	segOuter := Rect{a.s(8), tabTop + a.s(2), cw - a.s(8), tabBot - a.s(2)}
	drawRoundBox(memDC, segOuter, pal.segTrack, pal.hairline, a.s(9))
	for idx, h := range a.hits {
		if h.kind != hitTabAI && h.kind != hitTabTools {
			continue
		}
		active := (h.kind == hitTabAI && a.state.ActiveTab == TabAI) || (h.kind == hitTabTools && a.state.ActiveTab == TabTools)
		fg := pal.muted
		if active {
			fg = pal.titleFg
			drawRoundBox(memDC, h.rect, pal.segSelected, pal.border, a.s(7))
		} else if idx == a.hoverIdx {
			fg = pal.text
		}
		lbl := "DeepSeek AI 终端"
		if h.kind == hitTabTools {
			lbl = "暖通工具箱 (227)"
		}
		drawTextRect(memDC, lbl, h.rect, a.fontCat, fg, dtCenter|dtVCenter|dtSingleLine)
	}

	// 3. Apple HIG Compact Control Strip
	stripTop := tabBot
	stripBot := tabBot + stripH
	fillSolidRect(memDC, Rect{0, stripTop, cw, stripBot}, pal.stripBg)
	fillSolidRect(memDC, Rect{0, stripBot - 1, cw, stripBot}, pal.border)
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
				lbl = "浅色"
			} else {
				lbl = "深色"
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
		fg := pal.muted
		bd := pal.hairline
		if active {
			bg = pal.btnActive
			fg = pal.activeFg
			bd = pal.btnActive
		} else if idx == a.hoverIdx {
			bg = pal.btnHover
			fg = pal.text
			bd = pal.border
		}
		drawRoundBox(memDC, h.rect, bg, bd, a.s(7))
		drawTextRect(memDC, lbl, h.rect, a.fontSmall, fg, dtCenter|dtVCenter|dtSingleLine)
	}

	// 4. Tab-Specific Top Bar + Scrollable Body
	if a.state.ActiveTab == TabAI {
		// AI Quick Action Bar (Apple Tinted / Gray Pills)
		aiBarTop := stripBot
		aiBarBot := aiBarTop + a.s(28)
		fillSolidRect(memDC, Rect{0, aiBarTop, cw, aiBarBot}, pal.bg)
		fillSolidRect(memDC, Rect{0, aiBarBot - 1, cw, aiBarBot}, pal.hairline)
		for idx, h := range a.hits {
			var lbl string
			switch h.kind {
			case hitAIScan:
				lbl = "● 读当前图"
			case hitAIKeyHint:
				if a.dsSession != nil && strings.TrimSpace(a.dsSession.Config.APIKey) != "" {
					lbl = "API 已就绪"
				} else {
					lbl = "配置 /key"
				}
			case hitAIClear:
				lbl = "清空对话"
			default:
				continue
			}
			bg := pal.cardBg
			bd := pal.hairline
			fg := pal.muted
			if h.kind == hitAIScan {
				bg = pal.btnActive
				bd = pal.btnActive
				fg = pal.accentText
			} else if h.kind == hitAIKeyHint && a.dsSession != nil && strings.TrimSpace(a.dsSession.Config.APIKey) != "" {
				fg = pal.okText
			}
			if idx == a.hoverIdx {
				bg = pal.btnHover
				bd = pal.border
				fg = pal.text
			}
			drawRoundBox(memDC, h.rect, bg, bd, a.s(8))
			drawTextRect(memDC, lbl, h.rect, a.fontSmall, fg, dtCenter|dtVCenter|dtSingleLine)
		}

		// Render Apple HIG Grouped Inset Transcript Cards
		saved, _, _ := procSaveDC.Call(memDC)
		procIntersectClipRect.Call(memDC, uintptr(a.bodyRect.Left), uintptr(a.bodyRect.Top), uintptr(a.bodyRect.Right), uintptr(a.bodyRect.Bottom))

		a.aiMu.Lock()
		evCopy := append([]AgentEvent(nil), a.aiEvents...)
		a.aiMu.Unlock()

		y := a.bodyRect.Top + a.s(8) - a.scrollY
		padX := a.s(12)
		txtW := a.bodyRect.Width() - padX*2 - a.s(4)
		for _, ev := range evCopy {
			hBody := measureWrappedHeight(memDC, ev.Body, txtW, a.fontSmall)
			cardH := a.s(18) + hBody + a.s(10)
			if y+cardH >= a.bodyRect.Top && y <= a.bodyRect.Bottom {
				prefix := "· "
				titleCol := pal.muted
				bodyCol := pal.text
				cardFill := pal.bg
				cardBord := pal.bg
				switch ev.Kind {
				case "user":
					prefix = "> "
					titleCol = pal.accentText
					cardFill = pal.btnActive
					cardBord = pal.btnActive
				case "tool_call":
					prefix = "● "
					titleCol = pal.accentText
					bodyCol = pal.muted
				case "tool_result":
					prefix = "  └ "
					titleCol = pal.okText
					bodyCol = pal.muted
				case "assistant":
					prefix = "◆ "
					titleCol = pal.titleFg
					cardFill = pal.cardBg
					cardBord = pal.hairline
				case "error":
					prefix = "✕ "
					titleCol = pal.errFg
					bodyCol = pal.errFg
				}
				if cardFill != pal.bg {
					drawRoundBox(memDC, Rect{a.s(8), y, a.bodyRect.Right - a.s(6), y + cardH}, cardFill, cardBord, a.s(10))
				}
				drawTextRect(memDC, prefix+ev.Title, Rect{padX, y + a.s(4), a.bodyRect.Right - a.s(48), y + a.s(20)}, a.fontCode, titleCol, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
				drawTextRect(memDC, ev.Timestamp, Rect{a.bodyRect.Right - a.s(48), y + a.s(4), a.bodyRect.Right - a.s(12), y + a.s(20)}, a.fontSmall, pal.muted, dtRight|dtVCenter|dtSingleLine)
				drawTextRect(memDC, ev.Body, Rect{padX + a.s(2), y + a.s(21), padX + a.s(2) + txtW, y + cardH - a.s(4)}, a.fontSmall, bodyCol, dtLeft|dtWordBreak|dtEditControl)
			}
			y += cardH + a.s(5)
		}
		procRestoreDC.Call(memDC, saved)

		// Bottom Apple HIG Input Capsule + ONE Prominent Apple Blue Send Button (--accent-fill)
		promptTop := a.bodyRect.Bottom
		promptBot := ch - footerH
		fillSolidRect(memDC, Rect{0, promptTop, cw, promptBot}, pal.stripBg)
		fillSolidRect(memDC, Rect{0, promptTop, cw, promptTop + 1}, pal.border)
		promptBox := Rect{a.s(8), promptTop + a.s(5), cw - a.s(56), promptBot - a.s(5)}
		drawRoundBox(memDC, promptBox, pal.editBg, pal.border, a.s(10))
		drawTextRect(memDC, ">", Rect{a.s(11), promptTop + a.s(5), a.s(25), promptBot - a.s(5)}, a.fontCode, pal.accentText, dtCenter|dtVCenter|dtSingleLine)
		for idx, h := range a.hits {
			if h.kind == hitSendPrompt {
				bg := pal.accentFill
				bd := pal.accentFill
				if idx == a.hoverIdx {
					bg = pal.accent
					bd = pal.accent
				}
				drawRoundBox(memDC, h.rect, bg, bd, a.s(10))
				lbl := "发送"
				if a.aiBusy.Load() {
					lbl = "..."
				}
				drawTextRect(memDC, lbl, h.rect, a.fontCat, pal.prominentFg, dtCenter|dtVCenter|dtSingleLine)
			}
		}
	} else {
		// Tools Tab: Apple Rounded Search Capsule
		searchH := a.s(34)
		searchBox := Rect{a.s(8), stripBot + a.s(5), cw - a.s(8), stripBot + a.s(27)}
		drawRoundBox(memDC, searchBox, pal.editBg, pal.border, a.s(10))
		for idx, h := range a.hits {
			if h.kind == hitClearSearch {
				if idx == a.hoverIdx {
					drawRoundBox(memDC, Rect{h.rect.Left + 2, h.rect.Top + 2, h.rect.Right - 2, h.rect.Bottom - 2}, pal.catHover, pal.catHover, a.s(8))
				}
				drawTextRect(memDC, "×", h.rect, a.fontCat, pal.muted, dtCenter|dtVCenter|dtSingleLine)
			}
		}
		fillSolidRect(memDC, Rect{0, stripBot + searchH - 1, cw, stripBot + searchH}, pal.hairline)

		saved, _, _ := procSaveDC.Call(memDC)
		procIntersectClipRect.Call(memDC, uintptr(a.bodyRect.Left), uintptr(a.bodyRect.Top), uintptr(a.bodyRect.Right), uintptr(a.bodyRect.Bottom))

		q := strings.TrimSpace(a.query)
		if q != "" {
			matches := FilterCatalog(a.groups, q)
			hdrOff := a.s(6)
			if a.aiPlan != nil {
				hdrOff += a.s(68)
			}
			hdrR := Rect{a.s(10), a.bodyRect.Top + hdrOff - a.scrollY, a.bodyRect.Right - a.s(8), a.bodyRect.Top + hdrOff + a.s(20) - a.scrollY}
			drawTextRect(memDC, fmt.Sprintf("命令检索结果 (%d 项)", len(matches)), hdrR, a.fontSmall, pal.muted, dtLeft|dtVCenter|dtSingleLine)
		}

		cmdTitles := make(map[string]string, 256)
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
			r := Rect{h.rect.Left, h.rect.Top + a.bodyRect.Top - a.scrollY, h.rect.Right, h.rect.Bottom + a.bodyRect.Top - a.scrollY}
			if r.Bottom < a.bodyRect.Top || r.Top > a.bodyRect.Bottom {
				continue
			}
			hovered := idx == a.hoverIdx
			switch h.kind {
			case hitAIExecute:
				if a.aiPlan != nil {
					bg := pal.cardBg
					if hovered {
						bg = pal.btnHover
					}
					drawRoundBox(memDC, r, bg, pal.accent, a.s(10))
					drawTextRect(memDC, fmt.Sprintf("● %s (%s)", a.aiPlan.Title, a.aiPlan.Command),
						Rect{r.Left + a.s(10), r.Top + a.s(4), r.Right - a.s(10), r.Top + a.s(22)},
						a.fontCat, pal.accentText, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
					drawTextRect(memDC, a.aiPlan.Risk,
						Rect{r.Left + a.s(10), r.Top + a.s(22), r.Right - a.s(68), r.Top + a.s(38)},
						a.fontSmall, pal.muted, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
					drawTextRect(memDC, a.aiPlan.Summary,
						Rect{r.Left + a.s(10), r.Top + a.s(39), r.Right - a.s(68), r.Bottom - a.s(4)},
						a.fontSmall, pal.text, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
					btnR := Rect{r.Right - a.s(58), r.Top + a.s(28), r.Right - a.s(8), r.Bottom - a.s(8)}
					drawRoundBox(memDC, btnR, pal.accentFill, pal.accentFill, a.s(8))
					drawTextRect(memDC, "执行", btnR, a.fontSmall, pal.prominentFg, dtCenter|dtVCenter|dtSingleLine)
				}

			case hitToggleFav:
				bg := pal.catBg
				if hovered {
					bg = pal.catHover
				}
				drawRoundBox(memDC, r, bg, pal.hairline, a.s(8))
				caret := "▾"
				if !a.state.ShowFavorites {
					caret = "▸"
				}
				drawTextRect(memDC, caret+" 高频优先推荐 (12)", Rect{r.Left + a.s(8), r.Top, r.Right - a.s(8), r.Bottom}, a.fontCat, pal.text, dtLeft|dtVCenter|dtSingleLine)

			case hitCategory:
				g := a.groups[h.index]
				bg := pal.catBg
				if hovered {
					bg = pal.catHover
				}
				drawRoundBox(memDC, r, bg, pal.hairline, a.s(8))
				caret := "▸"
				if g.Expanded {
					caret = "▾"
				}
				drawTextRect(memDC, fmt.Sprintf("%s %s", caret, g.Name), Rect{r.Left + a.s(8), r.Top, r.Right - a.s(28), r.Bottom}, a.fontCat, pal.text, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
				drawTextRect(memDC, fmt.Sprintf("%d", len(g.Commands)), Rect{r.Right - a.s(28), r.Top, r.Right - a.s(8), r.Bottom}, a.fontCode, pal.muted, dtRight|dtVCenter|dtSingleLine)

			case hitCommand:
				bg := pal.btnBg
				bd := pal.hairline
				fg := pal.text
				codeFg := pal.badgeFg
				if hovered {
					bg = pal.btnActive
					bd = pal.btnActive
					fg = pal.titleFg
					codeFg = pal.accentText
				}
				drawRoundBox(memDC, r, bg, bd, a.s(8))
				if r.Width() < a.s(155) {
					title := FavoriteCommands[h.index].Title
					drawTextRect(memDC, title, Rect{r.Left + a.s(7), r.Top, r.Right - a.s(42), r.Bottom}, a.fontBtn, fg, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
					drawTextRect(memDC, h.cmdCode, Rect{r.Right - a.s(44), r.Top, r.Right - a.s(6), r.Bottom}, a.fontCode, codeFg, dtRight|dtVCenter|dtSingleLine)
				} else {
					title := cmdTitles[h.cmdCode]
					drawTextRect(memDC, title, Rect{r.Left + a.s(9), r.Top, r.Right - a.s(66), r.Bottom}, a.fontBtn, fg, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)
					drawTextRect(memDC, h.cmdCode, Rect{r.Right - a.s(66), r.Top, r.Right - a.s(7), r.Bottom}, a.fontCode, codeFg, dtRight|dtVCenter|dtSingleLine)
				}
			}
		}
		procRestoreDC.Call(memDC, saved)
	}

	// 5. Scrollbar
	fillSolidRect(memDC, a.scrollRect, pal.scrollTrk)
	if a.thumbRect.Height() > 0 {
		thCol := pal.scrollThm
		if a.dragScroll {
			thCol = pal.accent
		}
		drawRoundBox(memDC, a.thumbRect, thCol, thCol, a.s(4))
	}

	// 6. Footer (Apple Tinted Quick Actions + Live CAD/DeepSeek Status)
	fTop := ch - footerH
	fillSolidRect(memDC, Rect{0, fTop, cw, ch}, pal.footerBg)
	fillSolidRect(memDC, Rect{0, fTop, cw, fTop + 1}, pal.border)
	for idx, h := range a.hits {
		var lbl string
		switch h.kind {
		case hitFooterHub:
			lbl = "Claude 中心"
		case hitFooterStudio:
			lbl = "焓湿工作站"
		case hitFooterSet:
			lbl = "712 原厂库"
		case hitFooterHelp:
			lbl = "说明书"
		default:
			continue
		}
		bg := pal.btnBg
		bd := pal.hairline
		fg := pal.text
		if h.kind == hitFooterHub {
			bg = pal.btnActive
			bd = pal.btnActive
			fg = pal.accentText
		}
		if idx == a.hoverIdx {
			bg = pal.btnHover
			bd = pal.border
			fg = pal.titleFg
		}
		drawRoundBox(memDC, h.rect, bg, bd, a.s(8))
		drawTextRect(memDC, lbl, h.rect, a.fontSmall, fg, dtCenter|dtVCenter|dtSingleLine)
	}

	stY := fTop + a.s(32)
	cadSnap := a.getCADSnapshot()
	dotCol := pal.warnDot
	if cadSnap.Hwnd != 0 {
		dotCol = pal.okDot
	}
	drawDot(memDC, a.s(12), stY+a.s(8), a.s(3), dotCol)

	msg := a.statusText
	if a.hoverIdx >= 0 && a.hoverIdx < len(a.hits) && a.hits[a.hoverIdx].tip != "" {
		msg = a.hits[a.hoverIdx].tip
	} else if msg == "" {
		if cadSnap.Hwnd != 0 {
			dsTag := "离线"
			if a.dsSession != nil && strings.TrimSpace(a.dsSession.Config.APIKey) != "" {
				dsTag = a.dsSession.Config.Model
			}
			msg = fmt.Sprintf("%s 已连接 · DeepSeek: %s · 227 命令", cadSnap.Kind, dsTag)
		} else {
			msg = "等待 CAD 启动 (AutoCAD / 中望 / 浩辰)"
		}
	}
	drawTextRect(memDC, msg, Rect{a.s(21), stY, cw - a.s(6), ch - a.s(2)}, a.fontSmall, pal.muted, dtLeft|dtVCenter|dtSingleLine|dtEndEllipsis)

	frameSolidRect(memDC, Rect{0, 0, cw, ch}, pal.border)
	procBitBlt.Call(hdc, 0, 0, uintptr(cw), uintptr(ch), memDC, 0, 0, srccopy)
	procSelectObject.Call(memDC, oldBmp)
	procDeleteObject.Call(bmp)
	procDeleteDC.Call(memDC)
}

func (a *panelApp) setTheme(newTheme string) {
	if newTheme != ThemeDark && newTheme != ThemeLight {
		return
	}
	if a.state.Theme == newTheme {
		return
	}
	a.state.Theme = newTheme
	a.createFontsAndBrushes()
	a.saveState()
	a.invalidate()
	if a.editHwnd != 0 {
		procInvalidateRect.Call(a.editHwnd, 0, 1)
	}
}

func (a *panelApp) handleClick(idx int) {
	if idx < 0 || idx >= len(a.hits) {
		return
	}
	h := a.hits[idx]
	switch h.kind {
	case hitTitleDrag:
	case hitClose:
		a.saveState()
		procPostMessageW.Call(a.hwnd, wmClose, 0, 0)
	case hitCollapse:
		a.state.Collapsed = !a.state.Collapsed
		a.saveState()
		a.applyPosition(true)
		var cr winRect
		procGetClientRect.Call(a.hwnd, uintptr(unsafe.Pointer(&cr)))
		a.layoutSearchBox(cr.Right-cr.Left, cr.Bottom-cr.Top)
		a.invalidate()
	case hitTabAI:
		if a.state.ActiveTab != TabAI {
			a.state.ActiveTab = TabAI
			a.scrollY = 0
			a.saveState()
			var cr winRect
			procGetClientRect.Call(a.hwnd, uintptr(unsafe.Pointer(&cr)))
			a.layoutSearchBox(cr.Right-cr.Left, cr.Bottom-cr.Top)
			a.updateEditCue()
			a.invalidate()
		}
	case hitTabTools:
		if a.state.ActiveTab != TabTools {
			a.state.ActiveTab = TabTools
			a.scrollY = 0
			a.saveState()
			var cr winRect
			procGetClientRect.Call(a.hwnd, uintptr(unsafe.Pointer(&cr)))
			a.layoutSearchBox(cr.Right-cr.Left, cr.Bottom-cr.Top)
			a.updateEditCue()
			a.invalidate()
		}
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
			a.setTheme(ThemeLight)
		} else {
			a.setTheme(ThemeDark)
		}
	case hitSendMode:
		if a.state.SendMode == SendAuto {
			a.state.SendMode = SendKeystrokes
			a.statusText = "投递模式: 纯键入(绕开输入法)"
		} else {
			a.state.SendMode = SendAuto
			a.statusText = "投递模式: 自动直通(COPYDATA 优先)"
		}
		a.saveState()
		a.invalidate()
	case hitClearSearch:
		a.query = ""
		if a.editHwnd != 0 {
			empty, _ := syscall.UTF16PtrFromString("")
			procSendMessageW.Call(a.editHwnd, 0x000C, 0, uintptr(unsafe.Pointer(empty)))
		}
		a.scrollY = 0
		a.invalidate()
	case hitSendPrompt:
		a.submitAIPrompt()
	case hitAIScan:
		a.runDeepSeekPromptAsync("/scan", false)
	case hitAIKeyHint:
		if a.editHwnd != 0 {
			preset, _ := syscall.UTF16PtrFromString("/key sk-")
			procSendMessageW.Call(a.editHwnd, 0x000C, 0, uintptr(unsafe.Pointer(preset)))
			procSetFocus.Call(a.editHwnd)
			a.statusText = "请补全您的 DeepSeek API Key 后按 Enter 保存"
			a.invalidate()
		}
	case hitAIClear:
		a.dsSession.ClearHistory()
		a.aiMu.Lock()
		a.aiEvents = []AgentEvent{{
			Kind:      "system",
			Title:     "会话已重置",
			Body:      "已清空上下文。输入 /scan 读当前 CAD 图纸，或直接描述绘图需求。",
			Timestamp: time.Now().Format("15:04:05"),
		}}
		a.aiMu.Unlock()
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
	case hitFooterHub:
		if a.launchHermesHub() {
			a.statusText = "已启动 GeekLab v8.0 Claude Code 宽屏桌面中心"
			a.invalidate()
		} else {
			a.triggerCommand(h.cmdCode)
		}
	case hitCommand, hitFooterStudio, hitFooterSet, hitFooterHelp:
		a.triggerCommand(h.cmdCode)
	}
}

func (a *panelApp) launchHermesHub() bool {
	exe, err := os.Executable()
	if err != nil {
		return false
	}
	contentsDir := filepath.Dir(filepath.Dir(exe))
	cands := []string{}
	if runtime.GOARCH == "386" {
		cands = append(cands,
			filepath.Join(contentsDir, "hub", "GeekLab_HVAC_Hub_x86.exe"),
			filepath.Join(contentsDir, "hub", "GeekLab_HVAC_Hub_x64.exe"),
		)
	} else {
		cands = append(cands,
			filepath.Join(contentsDir, "hub", "GeekLab_HVAC_Hub_x64.exe"),
			filepath.Join(contentsDir, "hub", "GeekLab_HVAC_Hub_x86.exe"),
		)
	}
	for _, p := range cands {
		if st, err := os.Stat(p); err == nil && !st.IsDir() {
			cmd := exec.Command(p)
			cmd.Dir = filepath.Dir(p)
			if err := cmd.Start(); err == nil {
				return true
			}
		}
	}
	return false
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
			mmi.ptMinTrackSize.X = a.s(240)
		}
		mmi.ptMinTrackSize.Y = a.s(400)
		return 0

	case wmSize:
		cw := int32(lparam & 0xFFFF)
		ch := int32((lparam >> 16) & 0xFFFF)
		a.layoutSearchBox(cw, ch)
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
		if ctlID == idSearchEdit && code == enChange && a.state.ActiveTab == TabTools {
			a.query = getWindowText(a.editHwnd)
			a.scrollY = 0
			a.invalidate()
			return 0
		}

	case wmMouseWheel:
		delta := int16((wparam >> 16) & 0xFFFF)
		step := a.s(44)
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
			snapTol := a.s(28)
			cadSnap := a.getCADSnapshot()
			if cadSnap.Hwnd != 0 && !isWindowIconic(cadSnap.Hwnd) {
				if abs32(cur.Left-(cadSnap.Rect.Left+a.s(8))) <= snapTol {
					a.state.DockMode = DockLeft
					a.applyPosition(true)
				} else if abs32(cur.Right-(cadSnap.Rect.Right-a.s(10))) <= snapTol {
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

	case wmAppAIRefresh:
		// Auto-scroll terminal to bottom when new DeepSeek tool step arrives
		a.scrollY = 999999
		a.invalidate()
		return 0

	case wmAppThemeSync:
		a.statusMu.Lock()
		th := a.syncThemeQ
		a.statusMu.Unlock()
		if th != "" {
			a.setTheme(th)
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
		if a.bridge != nil {
			a.bridge.Close()
		}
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

	ds := NewDeepSeekSession("")
	welcomeBody := "输入 /key sk-你的DeepSeek密钥 即可启用 DeepSeek 双向读图与画图。\n示例：「读取当前图纸并在机房布置2台离心冷机与3台水泵」或输入 /scan 扫描图纸；在 CAD 命令行也可直接输入 DSDRAW。"
	if strings.TrimSpace(ds.Config.APIKey) != "" {
		welcomeBody = fmt.Sprintf("DeepSeek API 已就绪 (%s · %s)。\n点击上方「● 读当前图」或直接输入自然语言指令让 DeepSeek 读取 CAD 并直接落图（单步 UNDO 可撤回）。", ds.Config.Model, ds.Config.MaskedKey())
	}

	app := &panelApp{
		hInst:     hInst,
		cadAuto:   cadAuto,
		startedAt: time.Now(),
		state:     LoadPanelState(""),
		groups:    DefaultCatalog(),
		dsSession: ds,
		aiEvents: []AgentEvent{{
			Kind:      "system",
			Title:     "GeekLab × DeepSeek CAD 双向绘图终端",
			Body:      welcomeBody,
			Timestamp: time.Now().Format("15:04:05"),
		}},
		dpi:      1.0,
		hoverIdx: -1,
	}
	gApp = app

	// Start local HTTP sync bridge for live Panel <-> Studio theme & DXF insert linkage
	if br, err := StartPanelBridge("", SharedUIState{
		Theme:         app.state.Theme,
		DeepSeekReady: strings.TrimSpace(ds.Config.APIKey) != "",
		DeepSeekModel: ds.Config.Model,
	}); err == nil {
		br.OnThemeChange = func(th string) {
			app.statusMu.Lock()
			app.syncThemeQ = th
			app.statusMu.Unlock()
			if app.hwnd != 0 {
				procPostMessageW.Call(app.hwnd, wmAppThemeSync, 0, 0)
			}
		}
		br.OnCADCommand = func(cmd string) error {
			cadSnap := app.getCADSnapshot()
			_, err := DispatchCADCommand(cadSnap, cmd, app.state.SendMode)
			return err
		}
		br.OnInsertDXF = func(dxfBytes []byte, x, y, sc float64) (string, error) {
			cadSnap := app.getCADSnapshot()
			if cadSnap.Hwnd == 0 {
				return "", fmt.Errorf("未检测到运行中的 CAD 窗口")
			}
			tmp := os.TempDir()
			dxfPath := filepath.Join(tmp, "geeklab_studio_insert.dxf")
			if err := os.WriteFile(dxfPath, dxfBytes, 0o644); err != nil {
				return "", err
			}
			exec := &winCADExecutor{app: app}
			script := fmt.Sprintf("(hvac:ai-insert-studio-dxf %.2f %.2f %.2f)\n(princ)\n", x, y, sc)
			res, err := executeLispScriptInCAD(exec, script)
			if err != nil {
				return "", err
			}
			msg := summarizeCADResultJSON(res)
			app.postStatusAsync("图表工作站已直插 CAD: " + msg)
			return msg, nil
		}
		app.bridge = br
	}

	wc := wndClassExW{
		cbSize:        uint32(unsafe.Sizeof(wndClassExW{})),
		style:         csHRedraw | csVRedraw,
		lpfnWndProc:   syscall.NewCallback(wndProc),
		hInstance:     hInst,
		hCursor:       cursor,
		lpszClassName: clsPtr,
	}
	procRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc)))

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
		app.updateEditCue()
	}

	app.applyPosition(true)
	var cr winRect
	procGetClientRect.Call(hwnd, uintptr(unsafe.Pointer(&cr)))
	app.layoutSearchBox(cr.Right-cr.Left, cr.Bottom-cr.Top)
	app.syncSharedState()
	procShowWindow.Call(hwnd, swShowNoActivate)
	app.invalidate()

	procSetTimer.Call(hwnd, idTimerSync, 450, 0)

	var m winMsg
	for {
		ret, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(ret) <= 0 {
			break
		}
		// Intercept Enter key cleanly inside the prompt EDIT control when in AI Terminal tab!
		if m.Message == wmKeyDown && m.WParam == vkReturn && m.Hwnd == app.editHwnd && app.state.ActiveTab == TabAI {
			app.submitAIPrompt()
			continue
		}
		procTranslateMessage.Call(uintptr(unsafe.Pointer(&m)))
		procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}
}
