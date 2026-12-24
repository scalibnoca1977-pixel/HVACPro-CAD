;;; ============================================================================
;;; 暖通设计院CAD插件 - 03_duct.lsp
;;; 空调与通风风管系统绘图模块 (13个核心命令)
;;; 命令: FD, FDS, FDLJ, FDWT, FDST, FDBJ, FDBW, FDLG, FDRG, FDFW, FDJY, FDFL, FDED
;;; 全部采用原生 DXF 实体 (LWPOLYLINE/LINE/ARC) + HVACPRO XDATA，无代理对象兼容全版本
;;; ============================================================================

(if (null *hvac-duct-gid*) (setq *hvac-duct-gid* 1))

;; ----------------------------------------------------------------------------
;; 核心几何引擎: 偏移多段线(用于左/右对齐贴墙绘风管)与规范双线风管绘制
;; ----------------------------------------------------------------------------

(defun hvac:duct-offset-pts (pts dist / n i res p0 p1 p2 a1 a2 l1a l1b l2a l2b ip)
  (if (or (< (length pts) 2) (< (abs dist) 1e-6))
    pts
    (progn
      (setq n (length pts) res nil)
      (setq a1 (angle (nth 0 pts) (nth 1 pts)))
      (setq res (list (polar (nth 0 pts) (+ a1 (* 0.5 *hvac-pi*)) dist)))
      (setq i 1)
      (while (< i (1- n))
        (setq p0 (nth (1- i) pts) p1 (nth i pts) p2 (nth (1+ i) pts))
        (setq a1 (angle p0 p1) a2 (angle p1 p2))
        (setq l1a (polar p0 (+ a1 (* 0.5 *hvac-pi*)) dist)
              l1b (polar p1 (+ a1 (* 0.5 *hvac-pi*)) dist)
              l2a (polar p1 (+ a2 (* 0.5 *hvac-pi*)) dist)
              l2b (polar p2 (+ a2 (* 0.5 *hvac-pi*)) dist))
        (setq ip (inters l1a l1b l2a l2b nil))
        (if (and ip (< (distance ip p1) (* 6.0 (abs dist))))
          (setq res (append res (list (hvac:3d0 ip))))
          (setq res (append res (list (hvac:3d0 l1b) (hvac:3d0 l2a))))
        )
        (setq i (1+ i))
      )
      (setq a2 (angle (nth (- n 2) pts) (nth (1- n) pts)))
      (setq res (append res (list (polar (nth (1- n) pts) (+ a2 (* 0.5 *hvac-pi*)) dist))))
      res
    )
  )
)

(defun hvac:next-duct-gid (/ g)
  (setq g (strcat "D" (itoa *hvac-duct-gid*)))
  (setq *hvac-duct-gid* (1+ *hvac-duct-gid*))
  g
)

(defun hvac:duct-xdata (sys shape w h el q ins gid)
  (list
    (cons "TYPE"  "DUCT")
    (cons "SYS"   (strcase sys))
    (cons "SHAPE" (strcase shape))
    (cons "W"     (itoa (fix w)))
    (cons "H"     (itoa (fix h)))
    (cons "EL"    (hvac:num-str el 2))
    (cons "Q"     (itoa (fix q)))
    (cons "INS"   (itoa (fix ins)))
    (cons "GID"   gid)
  )
)

(defun hvac:duct-part-xdata (gid part-type)
  (list (cons "TYPE" part-type) (cons "GID" gid))
)

(defun hvac:draw-duct-seg-walls (p1 p2 hw lay ins ins-lay gid / ang n-l n-r l1 l2 r1 r2 il1 il2 ir1 ir2 wxd ixd)
  (setq ang (angle p1 p2))
  (setq n-l (+ ang (* 0.5 *hvac-pi*))
        n-r (- ang (* 0.5 *hvac-pi*)))
  (setq l1 (polar p1 n-l hw) l2 (polar p2 n-l hw)
        r1 (polar p1 n-r hw) r2 (polar p2 n-r hw))
  (setq wxd (if gid (hvac:duct-part-xdata gid "DUCT_WALL") nil))
  (setq ixd (if gid (hvac:duct-part-xdata gid "DUCT_INS") nil))
  (hvac:make-line l1 l2 lay wxd)
  (hvac:make-line r1 r2 lay wxd)
  (if (and ins (> ins 0.0) ins-lay)
    (progn
      (setq il1 (polar p1 n-l (+ hw ins)) il2 (polar p2 n-l (+ hw ins))
            ir1 (polar p1 n-r (+ hw ins)) ir2 (polar p2 n-r (+ hw ins)))
      (hvac:make-line il1 il2 ins-lay ixd)
      (hvac:make-line ir1 ir2 ins-lay ixd)
    )
  )
)

(defun hvac:draw-duct-cap (pt ang hw lay gid / p-l p-r wxd)
  (setq p-l (polar pt (+ ang (* 0.5 *hvac-pi*)) hw)
        p-r (polar pt (- ang (* 0.5 *hvac-pi*)) hw))
  (setq wxd (if gid (hvac:duct-part-xdata gid "DUCT_WALL") nil))
  (hvac:make-line p-l p-r lay wxd)
)

(defun hvac:draw-duct-elbow-geom (p0 p1 p2 w lay cen-lay ins ins-lay gid /
                                  v1x v1y v2x v2y len1 len2 cross dot
                                  theta half-t rc tdist max-t bis-ang cen-pt
                                  r-in r-out t1 t2 ang-c1 ang-c2 a-start a-end hw wxd ixd)
  ;; 返回 (t1 t2) 分别为前段终点与后段起点；若共线或过短则返回 (p1 p1)
  (setq hw (* 0.5 (float w)))
  (setq len1 (distance p0 p1) len2 (distance p1 p2))
  (setq wxd (if gid (hvac:duct-part-xdata gid "DUCT_WALL") nil))
  (setq ixd (if gid (hvac:duct-part-xdata gid "DUCT_INS") nil))
  (if (or (< len1 1.0) (< len2 1.0))
    (list p1 p1)
    (progn
      (setq v1x (/ (- (car p0) (car p1)) len1)
            v1y (/ (- (cadr p0) (cadr p1)) len1)
            v2x (/ (- (car p2) (car p1)) len2)
            v2y (/ (- (cadr p2) (cadr p1)) len2))
      (setq dot (hvac:clamp (+ (* v1x v2x) (* v1y v2y)) -1.0 1.0))
      (setq cross (- (* v1x v2y) (* v1y v2x)))
      (if (< (abs cross) 0.02)
        (list p1 p1)
        (progn
          (setq theta (atan (sqrt (max 0.0 (- 1.0 (* dot dot)))) dot))
          (setq half-t (* 0.5 theta))
          ;; 中心线转弯半径取 1.0*W (内半径 0.5*W, 外半径 1.5*W，符合国标低阻弯头)
          (setq rc (float w))
          (setq tdist (/ rc (hvac:tan half-t)))
          (setq max-t (* 0.45 (min len1 len2)))
          (if (> tdist max-t)
            (progn
              (setq tdist max-t)
              (setq rc (* tdist (hvac:tan half-t)))
            )
          )
          (if (< rc (* 0.52 (float w)))
            (list p1 p1)
            (progn
              (setq t1 (list (+ (car p1) (* v1x tdist)) (+ (cadr p1) (* v1y tdist)) 0.0))
              (setq t2 (list (+ (car p1) (* v2x tdist)) (+ (cadr p1) (* v2y tdist)) 0.0))
              (setq bis-ang (angle '(0.0 0.0) (list (+ v1x v2x) (+ v1y v2y))))
              (setq cen-pt (polar p1 bis-ang (/ rc (sin half-t))))
              (setq r-in (- rc hw) r-out (+ rc hw))
              (setq ang-c1 (angle cen-pt t1)
                    ang-c2 (angle cen-pt t2))
              (if (> cross 0.0)
                (setq a-start ang-c2 a-end ang-c1)
                (setq a-start ang-c1 a-end ang-c2)
              )
              (if lay
                (progn
                  (hvac:make-arc cen-pt r-in a-start a-end lay wxd)
                  (hvac:make-arc cen-pt r-out a-start a-end lay wxd)
                  (hvac:make-line (polar cen-pt ang-c1 r-in) (polar cen-pt ang-c1 r-out) lay wxd)
                  (hvac:make-line (polar cen-pt ang-c2 r-in) (polar cen-pt ang-c2 r-out) lay wxd)
                )
              )
              (if cen-lay (hvac:make-arc cen-pt rc a-start a-end cen-lay nil))
              (if (and ins (> ins 0.0) ins-lay)
                (progn
                  (if (> (- r-in ins) 10.0)
                    (hvac:make-arc cen-pt (- r-in ins) a-start a-end ins-lay ixd)
                  )
                  (hvac:make-arc cen-pt (+ r-out ins) a-start a-end ins-lay ixd)
                )
              )
              (list t1 t2)
            )
          )
        )
      )
    )
  )
)

(defun hvac:delete-duct-parts (gid part-filter / ss i ent xd typ)
  ;; 删除属于指定风管组 GID 的外壁/保温图元 (part-filter 为 nil 表示外壁与保温全删)
  (if (and gid (> (strlen gid) 0))
    (progn
      (setq ss (ssget "X" '((0 . "LINE,ARC"))))
      (if ss
        (progn
          (setq i 0)
          (while (< i (sslength ss))
            (setq ent (ssname ss i) xd (hvac:xdata-get ent))
            (if (and xd (= (hvac:alist-get "GID" xd "") gid))
              (progn
                (setq typ (hvac:alist-get "TYPE" xd ""))
                (if (or (null part-filter) (= typ part-filter))
                  (entdel ent)
                )
              )
            )
            (setq i (1+ i))
          )
        )
      )
    )
  )
)

(defun hvac:draw-duct-run (pts sys shape w h el q ins draw-cen auto-label /
                           lay cen-lay ins-lay hw n i trims p0 p1 p2
                           seg-s seg-e xd cen-ent mid-pt ang lbl gid)
  (setq lay (hvac:duct-layer sys))
  (setq cen-lay (if draw-cen (hvac:ensure-layer "H-DUCT-CEN" 9 "CENTER" 13) nil))
  (setq ins-lay (if (> ins 0.0) (hvac:ensure-layer "H-DUCT-INS" 8 "DASHED" 15) nil))
  (setq hw (* 0.5 (float w)))
  (setq n (length pts))
  (if (< n 2)
    nil
    (progn
      (setq gid (hvac:next-duct-gid))
      ;; 1. 写入带完整工程属性 XDATA 的中心多段线 (供统计 CLFG / 标注 FDBZ / 编辑 FDED 直接读取)
      (setq xd (hvac:duct-xdata sys shape w h el q ins gid))
      (setq cen-ent (hvac:make-lwpoly pts nil (if cen-lay cen-lay lay) 0.0 xd))

      ;; 2. 预计算每个拐点的切点裁剪对并绘圆弧弯头
      (setq trims nil i 1)
      (while (< i (1- n))
        (setq p0 (nth (1- i) pts) p1 (nth i pts) p2 (nth (1+ i) pts))
        (setq trims (append trims (list (hvac:draw-duct-elbow-geom p0 p1 p2 w lay nil ins ins-lay gid))))
        (setq i (1+ i))
      )

      ;; 3. 绘制每一段直风管外壁与保温线
      (setq i 0)
      (while (< i (1- n))
        (setq seg-s (if (= i 0) (nth 0 pts) (cadr (nth (1- i) trims))))
        (setq seg-e (if (= i (- n 2)) (nth (1- n) pts) (car (nth i trims))))
        (if (> (distance seg-s seg-e) 1.0)
          (hvac:draw-duct-seg-walls seg-s seg-e hw lay ins ins-lay gid)
        )
        (setq i (1+ i))
      )

      ;; 4. 起止端头封口线
      (hvac:draw-duct-cap (nth 0 pts) (angle (nth 0 pts) (nth 1 pts)) hw lay gid)
      (hvac:draw-duct-cap (nth (1- n) pts) (angle (nth (- n 2) pts) (nth (1- n) pts)) hw lay gid)

      ;; 5. 可选自动管上标注
      (if auto-label
        (progn
          (setq mid-pt (hvac:midpt (nth 0 pts) (nth 1 pts)))
          (setq ang (hvac:readable-ang (angle (nth 0 pts) (nth 1 pts))))
          (setq lbl
            (if (= (strcase shape) "ROUND")
              (strcat (strcase sys) " %%c" (itoa (fix w)) " H+" (hvac:num-str el 2))
              (strcat (strcase sys) " " (itoa (fix w)) "x" (itoa (fix h)) " H+" (hvac:num-str el 2))
            )
          )
          (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
          (hvac:make-text (polar mid-pt (+ ang (* 0.5 *hvac-pi*)) (+ hw (* 0.6 (hvac:th))))
                          lbl (hvac:th) ang "H-ANNO" "C" nil)
        )
      )
      cen-ent
    )
  )
)

;; ----------------------------------------------------------------------------
;; 命令 1: FD - 智能绘制双线矩形/圆形风管 (支持居中/左齐/右齐、回退U、连续绘制)
;; ----------------------------------------------------------------------------

(defun c:FD (/ dcl-id res sys-list sys-idx draw-cen auto-lbl pts cen-pts p1 pt off-d keep-draw)
  (hvac:init-defaults)
  (setq sys-list '("SF" "HF" "XF" "PF" "PY" "BF" "JY"))
  (setq draw-cen T auto-lbl T)
  (setq dcl-id (hvac:open-dialog "hvac_duct_draw"))
  (if dcl-id
    (progn
      (hvac:populate-list "pop_sys" '("SF - 空调送风" "HF - 空调回风" "XF - 新风" "PF - 排风"
                                      "PY - 消防排烟" "BF - 消防补风" "JY - 加压送风"))
      (setq sys-idx (hvac:list-index *hvac-duct-sys* sys-list))
      (set_tile "pop_sys" (if sys-idx (itoa sys-idx) "0"))
      (set_tile "rad_rect" (if (= *hvac-duct-shape* "RECT") "1" "0"))
      (set_tile "rad_round" (if (= *hvac-duct-shape* "ROUND") "1" "0"))
      (set_tile "rad_ac" (if (= *hvac-duct-align* "C") "1" "0"))
      (set_tile "rad_al" (if (= *hvac-duct-align* "L") "1" "0"))
      (set_tile "rad_ar" (if (= *hvac-duct-align* "R") "1" "0"))
      (set_tile "ed_w" (itoa (fix *hvac-duct-w*)))
      (set_tile "ed_h" (itoa (fix *hvac-duct-h*)))
      (set_tile "ed_el" (hvac:num-str *hvac-duct-el* 2))
      (set_tile "ed_q" (itoa (fix *hvac-duct-q*)))
      (set_tile "ed_ins" (itoa (fix *hvac-duct-ins*)))
      (set_tile "chk_cen" "1")
      (set_tile "chk_lbl" "1")
      (action_tile "accept"
        (strcat
          "(setq *hvac-duct-sys* (nth (atoi (get_tile \"pop_sys\")) sys-list)"
          "      *hvac-duct-shape* (if (= (get_tile \"rad_round\") \"1\") \"ROUND\" \"RECT\")"
          "      *hvac-duct-align* (cond ((= (get_tile \"rad_al\") \"1\") \"L\") ((= (get_tile \"rad_ar\") \"1\") \"R\") (T \"C\"))"
          "      *hvac-duct-w* (max 100.0 (atof (get_tile \"ed_w\")))"
          "      *hvac-duct-h* (max 100.0 (atof (get_tile \"ed_h\")))"
          "      *hvac-duct-el* (atof (get_tile \"ed_el\"))"
          "      *hvac-duct-q* (max 0.0 (atof (get_tile \"ed_q\")))"
          "      *hvac-duct-ins* (max 0.0 (atof (get_tile \"ed_ins\")))"
          "      draw-cen (= (get_tile \"chk_cen\") \"1\")"
          "      auto-lbl (= (get_tile \"chk_lbl\") \"1\"))"
          "(done_dialog 1)"
        )
      )
      (action_tile "cancel" "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
    )
    (setq res 1)
  )
  (if (= res 1)
    (progn
      (hvac:begin-cmd)
      (princ (strcat "\n[FD] 当前风管: " *hvac-duct-sys* " "
                     (if (= *hvac-duct-shape* "ROUND")
                       (strcat "D=" (itoa (fix *hvac-duct-w*)))
                       (strcat (itoa (fix *hvac-duct-w*)) "x" (itoa (fix *hvac-duct-h*)))
                     )
                     " 对齐:" *hvac-duct-align*
                     " 标高+" (hvac:num-str *hvac-duct-el* 2) "m"))
      (setq keep-draw T)
      (while keep-draw
        (setq p1 (getpoint "\n指定风管起点 [回车退出FD]: "))
        (if p1
          (progn
            (setq pts (list (hvac:3d0 p1)))
            (setq pt T)
            (while pt
              (initget "Undo")
              (setq pt (getpoint (last pts) "\n指定下一点 [回退(U)/回车完成本段]: "))
              (cond
                ((= pt "Undo")
                 (if (> (length pts) 1)
                   (progn
                     (setq pts (reverse (cdr (reverse pts))))
                     (redraw)
                     (princ "\n  -> 已回退上一节点。")
                   )
                   (princ "\n  -> 已在起点，无法继续回退。")
                 )
                )
                ((listp pt)
                 (setq pts (append pts (list (hvac:3d0 pt))))
                 (grdraw (nth (- (length pts) 2) pts) (last pts) 3 1)
                )
                (T (setq pt nil))
              )
            )
            (redraw)
            (if (>= (length pts) 2)
              (progn
                ;; 左对齐(L): 所点路径为左外壁，中心线向右偏移 -W/2; 右对齐(R): 向左偏移 +W/2
                (setq off-d (cond
                              ((= *hvac-duct-align* "L") (* -0.5 *hvac-duct-w*))
                              ((= *hvac-duct-align* "R") (*  0.5 *hvac-duct-w*))
                              (T 0.0)
                            ))
                (setq cen-pts (hvac:duct-offset-pts pts off-d))
                (hvac:draw-duct-run cen-pts *hvac-duct-sys* *hvac-duct-shape*
                                    *hvac-duct-w* *hvac-duct-h* *hvac-duct-el*
                                    *hvac-duct-q* *hvac-duct-ins* draw-cen auto-lbl)
                (princ (strcat "\n[FD] 本段风管完成，中心线长: "
                               (hvac:num-str (/ (hvac:poly-length cen-pts nil) 1000.0) 2) " m"))
              )
            )
          )
          (setq keep-draw nil)
        )
      )
      (hvac:end-cmd)
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 2: FDS - 单线中心线批量转双线风管 (支持矩形/圆形、可选保留原线与自动标注)
;; ----------------------------------------------------------------------------

(defun c:FDS (/ ss i ent ed etype pts cnt w h sys shape del-src lbl-ans)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq sys (getstring (strcat "\n输入风管系统代号(SF/HF/XF/PF/PY/BF/JY) <" *hvac-duct-sys* ">: ")))
  (if (> (strlen sys) 0) (setq *hvac-duct-sys* (strcase sys)))
  (initget "Rect Round")
  (setq shape (getkword "\n风管断面形状 [矩形(Rect)/圆形(Round)] <Rect>: "))
  (setq shape (if (= shape "Round") "ROUND" "RECT"))
  (setq w (getreal (strcat "\n输入风管宽W/直径D(mm) <" (itoa (fix *hvac-duct-w*)) ">: ")))
  (if (and w (> w 0.0)) (setq *hvac-duct-w* w))
  (if (= shape "RECT")
    (progn
      (setq h (getreal (strcat "\n输入风管高度 H(mm) <" (itoa (fix *hvac-duct-h*)) ">: ")))
      (if (and h (> h 0.0)) (setq *hvac-duct-h* h))
    )
    (setq *hvac-duct-h* *hvac-duct-w*)
  )
  (initget "Yes No")
  (setq del-src (getkword "\n转换后是否删除原单线? [Yes/No] <Yes>: "))
  (if (null del-src) (setq del-src "Yes"))
  (initget "Yes No")
  (setq lbl-ans (getkword "\n是否自动添加管上规格标注? [Yes/No] <Yes>: "))
  (if (null lbl-ans) (setq lbl-ans "Yes"))
  (princ "\n请选择要转换为双线风管的单线 (LINE / LWPOLYLINE): ")
  (setq ss (ssget '((0 . "LINE,LWPOLYLINE"))))
  (if ss
    (progn
      (setq i 0 cnt 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent) etype (cdr (assoc 0 ed)))
        (setq pts
          (if (= etype "LINE")
            (list (hvac:3d0 (cdr (assoc 10 ed))) (hvac:3d0 (cdr (assoc 11 ed))))
            (mapcar 'hvac:3d0 (hvac:lwpoly-verts ent))
          )
        )
        (if (>= (length pts) 2)
          (progn
            (hvac:draw-duct-run pts *hvac-duct-sys* shape *hvac-duct-w* *hvac-duct-h*
                                *hvac-duct-el* *hvac-duct-q* *hvac-duct-ins* T (= lbl-ans "Yes"))
            (if (= del-src "Yes") (entdel ent))
            (setq cnt (1+ cnt))
          )
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[FDS] 已批量转换 " (itoa cnt) " 条风管中心线为规范双线风管。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 2B (新增): FDLJ - 风管自动连接 (L型自动弯头对接 / T型三通分支自动连接)
;; ----------------------------------------------------------------------------

(defun c:FDLJ (/ pk1 pk2 e1 e2 c1 c2 p1a p1b p2a p2b ip xd1 xd2 sys w1 w2 lay hw1 hw2
                 on1 ang1 ang2 d2a d2b far1 far2)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n[FDLJ] 风管智能连接: 点选两条风管中心线自动生成 L型弯头 或 T型三通连接。")
  (setq pk1 (entsel "\n1. 点选主风管(第1条风管)中心线: "))
  (if pk1 (setq pk2 (entsel "\n2. 点选待连接风管(第2条风管)中心线: ")))
  (if (and pk1 pk2)
    (progn
      (setq e1 (car pk1) e2 (car pk2))
      (setq c1 (hvac:closest-seg-on-ent e1 (hvac:3d0 (cadr pk1)))
            c2 (hvac:closest-seg-on-ent e2 (hvac:3d0 (cadr pk2))))
      (if (and c1 c2)
        (progn
          (setq p1a (nth 2 c1) p1b (nth 3 c1)
                p2a (nth 2 c2) p2b (nth 3 c2))
          (setq ip (inters p1a p1b p2a p2b nil))
          (if (null ip)
            (princ "\n[FDLJ] 所选两段风管平行，无法求交连接。")
            (progn
              (setq ip (hvac:3d0 ip))
              (setq xd1 (hvac:xdata-get e1) xd2 (hvac:xdata-get e2))
              (setq sys (if xd1 (hvac:alist-get "SYS" xd1 *hvac-duct-sys*) *hvac-duct-sys*))
              (setq w1 (if xd1 (atof (hvac:alist-get "W" xd1 (itoa (fix *hvac-duct-w*)))) *hvac-duct-w*))
              (setq w2 (if xd2 (atof (hvac:alist-get "W" xd2 (itoa (fix (* 0.7 w1))))) (* 0.7 w1)))
              (setq lay (hvac:duct-layer sys) hw1 (* 0.5 w1) hw2 (* 0.5 w2))
              ;; 判断交点 ip 是否位于第1条风管段内部 (即 T型三通) 还是两端延伸处 (L型弯头)
              (setq on1 (< (+ (distance (hvac:2d p1a) (hvac:2d ip)) (distance (hvac:2d ip) (hvac:2d p1b)))
                           (+ (distance (hvac:2d p1a) (hvac:2d p1b)) 50.0)))
              (setq d2a (distance (hvac:2d ip) (hvac:2d p2a))
                    d2b (distance (hvac:2d ip) (hvac:2d p2b)))
              (setq far2 (if (> d2a d2b) p2a p2b))
              (if on1
                (progn
                  ;; T 型三通连接: 补齐支管段至主管壁 + 规范三通导流喉口
                  (setq ang1 (angle p1a p1b) ang2 (angle ip far2))
                  (hvac:draw-duct-seg-walls (polar ip ang2 hw1) far2 hw2 lay 0.0 nil nil)
                  (hvac:make-line (polar (polar ip ang2 hw1) (+ ang2 (* 0.5 *hvac-pi*)) hw2)
                                  (polar (polar ip ang2 hw1) (- ang2 (* 0.5 *hvac-pi*)) hw2) lay nil)
                  ;; 导流斜角喉口
                  (hvac:make-line (polar (polar ip ang2 hw1) (+ ang2 (* 0.5 *hvac-pi*)) (+ hw2 100.0))
                                  (polar (polar ip ang2 (+ hw1 100.0)) (+ ang2 (* 0.5 *hvac-pi*)) hw2) lay nil)
                  (hvac:make-line (polar (polar ip ang2 hw1) (- ang2 (* 0.5 *hvac-pi*)) (+ hw2 100.0))
                                  (polar (polar ip ang2 (+ hw1 100.0)) (- ang2 (* 0.5 *hvac-pi*)) hw2) lay nil)
                  (princ (strcat "\n[FDLJ] 已完成 T型三通自动分支连接 (主管W=" (itoa (fix w1)) ", 支管W=" (itoa (fix w2)) ")。"))
                )
                (progn
                  ;; L 型弯头连接: 取两条风管的远端点生成标准圆弧弯头
                  (setq far1 (if (> (distance (hvac:2d ip) (hvac:2d p1a)) (distance (hvac:2d ip) (hvac:2d p1b))) p1a p1b))
                  (hvac:draw-duct-elbow-geom far1 ip far2 (max w1 w2) lay
                                             (hvac:ensure-layer "H-DUCT-CEN" 9 "CENTER" 13) 0.0 nil nil)
                  (princ (strcat "\n[FDLJ] 已完成 L型标准圆弧弯头自动连接 (W=" (itoa (fix (max w1 w2))) ")。"))
                )
              )
            )
          )
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 3: FDWT - 绘制标准圆弧风管弯头 (带可选导流叶片)
;; ----------------------------------------------------------------------------

(defun c:FDWT (/ p1 p2 p3 w lay vane-ans)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq w (getreal (strcat "\n输入弯头风管宽度 W(mm) <" (itoa (fix *hvac-duct-w*)) ">: ")))
  (if (and w (> w 0.0)) (setq *hvac-duct-w* w))
  (initget "Yes No")
  (setq vane-ans (getkword "\n是否绘制弯头导流叶片? [Yes/No] <No>: "))
  (setq p1 (getpoint "\n指定弯头入口方向点: "))
  (if p1 (setq p2 (getpoint p1 "\n指定弯头拐角交点: ")))
  (if p2 (setq p3 (getpoint p2 "\n指定弯头出口方向点: ")))
  (if (and p1 p2 p3)
    (progn
      (setq lay (hvac:duct-layer *hvac-duct-sys*))
      (hvac:draw-duct-elbow-geom (hvac:3d0 p1) (hvac:3d0 p2) (hvac:3d0 p3)
                                 *hvac-duct-w* lay (hvac:ensure-layer "H-DUCT-CEN" 9 "CENTER" 13)
                                 0.0 nil nil)
      (if (= vane-ans "Yes")
        (hvac:draw-duct-elbow-geom (hvac:3d0 p1) (hvac:3d0 p2) (hvac:3d0 p3)
                                   (* 0.35 *hvac-duct-w*) (hvac:ensure-layer "H-DUCT-INS" 8 "DASHED" 15)
                                   nil 0.0 nil nil)
      )
      (princ "\n[FDWT] 标准风管弯头绘制完成。")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 4: FDST - 绘制风管三通 / 四通 (T型三通 / 四通)
;; ----------------------------------------------------------------------------

(defun c:FDST (/ mode p-cen p-dir ang w-main w-br lay hw-m hw-b l-stub
                 p-l1 p-l2 p-r1 p-r2 b1 b2 b3 b4)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "T X")
  (setq mode (getkword "\n选择管件类型 [三通(T)/四通(X)] <T>: "))
  (if (null mode) (setq mode "T"))
  (setq w-main (getreal (strcat "\n主管宽度 W1(mm) <" (itoa (fix *hvac-duct-w*)) ">: ")))
  (if (or (null w-main) (<= w-main 0.0)) (setq w-main *hvac-duct-w*))
  (setq w-br (getreal (strcat "\n支管宽度 W2(mm) <" (itoa (fix (* 0.6 w-main))) ">: ")))
  (if (or (null w-br) (<= w-br 0.0)) (setq w-br (* 0.6 w-main)))
  (setq p-cen (getpoint "\n指定三通/四通中心点: "))
  (if p-cen (setq p-dir (getpoint p-cen "\n指定主管前进方向: ")))
  (if (and p-cen p-dir)
    (progn
      (setq ang (angle p-cen p-dir))
      (setq lay (hvac:duct-layer *hvac-duct-sys*))
      (setq hw-m (* 0.5 w-main) hw-b (* 0.5 w-br))
      (setq l-stub (+ hw-b 200.0))
      (setq p-l1 (hvac:rot-pt (list (- l-stub) hw-m) p-cen ang)
            p-l2 (hvac:rot-pt (list l-stub hw-m) p-cen ang)
            p-r1 (hvac:rot-pt (list (- l-stub) (- hw-m)) p-cen ang)
            p-r2 (hvac:rot-pt (list l-stub (- hw-m)) p-cen ang))
      (hvac:make-line p-l1 (hvac:rot-pt (list (- hw-b) hw-m) p-cen ang) lay nil)
      (hvac:make-line (hvac:rot-pt (list hw-b hw-m) p-cen ang) p-l2 lay nil)
      (setq b1 (hvac:rot-pt (list (- hw-b) hw-m) p-cen ang)
            b2 (hvac:rot-pt (list (- hw-b) (+ hw-m 250.0)) p-cen ang)
            b3 (hvac:rot-pt (list hw-b (+ hw-m 250.0)) p-cen ang)
            b4 (hvac:rot-pt (list hw-b hw-m) p-cen ang))
      (hvac:make-lwpoly (list b1 b2 b3 b4) nil lay 0.0 nil)
      (hvac:make-line (hvac:rot-pt (list (- (- hw-b) 80.0) hw-m) p-cen ang)
                      (hvac:rot-pt (list (- hw-b) (+ hw-m 80.0)) p-cen ang) lay nil)
      (if (= mode "X")
        (progn
          (hvac:make-line p-r1 (hvac:rot-pt (list (- hw-b) (- hw-m)) p-cen ang) lay nil)
          (hvac:make-line (hvac:rot-pt (list hw-b (- hw-m)) p-cen ang) p-r2 lay nil)
          (hvac:make-lwpoly
            (list (hvac:rot-pt (list (- hw-b) (- hw-m)) p-cen ang)
                  (hvac:rot-pt (list (- hw-b) (- (- hw-m) 250.0)) p-cen ang)
                  (hvac:rot-pt (list hw-b (- (- hw-m) 250.0)) p-cen ang)
                  (hvac:rot-pt (list hw-b (- hw-m)) p-cen ang))
            nil lay 0.0 nil)
        )
        (hvac:make-line p-r1 p-r2 lay nil)
      )
      (hvac:make-line p-l1 p-r1 lay nil)
      (hvac:make-line p-l2 p-r2 lay nil)
      (princ (strcat "\n[FDST] 已绘制风管" (if (= mode "X") "四通" "三通") "。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 5: FDBJ - 风管大小头 (同心/左偏心/右偏心变径 / 天圆地方)
;; ----------------------------------------------------------------------------

(defun c:FDBJ (/ align w1 w2 len p1 p2 ang lay y1l y1r y2l y2r pts)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "C L R T")
  (setq align (getkword "\n选择变径形式 [同心(C)/左平(L)/右平(R)/天圆地方(T)] <C>: "))
  (if (null align) (setq align "C"))
  (setq w1 (getreal (strcat "\n入口风管宽度 W1(mm) <" (itoa (fix *hvac-duct-w*)) ">: ")))
  (if (or (null w1) (<= w1 0.0)) (setq w1 *hvac-duct-w*))
  (setq w2 (getreal (strcat "\n出口风管宽度 W2(mm) <" (itoa (fix (* 0.75 w1))) ">: ")))
  (if (or (null w2) (<= w2 0.0)) (setq w2 (* 0.75 w1)))
  (setq len (max 300.0 (* 2.5 (abs (- w1 w2)))))
  (setq p1 (getpoint "\n指定变径起点中心: "))
  (if p1 (setq p2 (getpoint p1 "\n指定风管延伸方向: ")))
  (if (and p1 p2)
    (progn
      (setq ang (angle p1 p2))
      (setq lay (hvac:duct-layer *hvac-duct-sys*))
      (cond
        ((= align "L")
         (setq y1l (* 0.5 w1) y1r (* -0.5 w1)
               y2l (* 0.5 w1) y2r (- (* 0.5 w1) w2))
        )
        ((= align "R")
         (setq y1l (* 0.5 w1) y1r (* -0.5 w1)
               y2l (+ (* -0.5 w1) w2) y2r (* -0.5 w1))
        )
        (T
         (setq y1l (* 0.5 w1) y1r (* -0.5 w1)
               y2l (* 0.5 w2) y2r (* -0.5 w2))
        )
      )
      (setq pts
        (list
          (hvac:rot-pt (list 0.0 y1l) p1 ang)
          (hvac:rot-pt (list len y2l) p1 ang)
          (hvac:rot-pt (list len y2r) p1 ang)
          (hvac:rot-pt (list 0.0 y1r) p1 ang)
        )
      )
      (hvac:make-lwpoly pts T lay 0.0
        (list '("TYPE" . "FITTING") '("SUB" . "REDUCER")
              (cons "SYS" *hvac-duct-sys*) (cons "W1" (itoa (fix w1))) (cons "W2" (itoa (fix w2)))))
      (if (= align "T")
        (progn
          (hvac:make-line (nth 0 pts) (hvac:rot-pt (list len 0.0) p1 ang) lay nil)
          (hvac:make-line (nth 3 pts) (hvac:rot-pt (list len 0.0) p1 ang) lay nil)
        )
      )
      (princ (strcat "\n[FDBJ] 已绘制变径大小头 (" (itoa (fix w1)) "->" (itoa (fix w2))
                     ", 规范长 L=" (itoa (fix len)) "mm)。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 6: FDBW - 风管一键添加 / 删除保温层 (支持弯头圆弧保温 + 局部/全图删除)
;; ----------------------------------------------------------------------------

(defun c:FDBW (/ mode del-scope ins ss i ent xd pts n w hw ins-lay gid trims j p0 p1 p2
                 seg-s seg-e ang n-l n-r ixd cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Add Del")
  (setq mode (getkword "\n风管保温操作 [添加保温(Add)/删除保温层(Del)] <Add>: "))
  (if (null mode) (setq mode "Add"))
  (if (= mode "Del")
    (progn
      (initget "Select All")
      (setq del-scope (getkword "\n删除范围 [框选风管保温(Select)/全图清除H-DUCT-INS(All)] <Select>: "))
      (if (= del-scope "All")
        (setq ss (ssget "X" '((8 . "H-DUCT-INS"))))
        (progn
          (princ "\n请框选要删除的保温层线或风管中心线: ")
          (setq ss (ssget '((0 . "LINE,ARC,LWPOLYLINE"))))
        )
      )
      (if ss
        (progn
          (setq i 0 cnt 0)
          (while (< i (sslength ss))
            (setq ent (ssname ss i))
            (cond
              ((= (strcase (cdr (assoc 8 (entget ent)))) "H-DUCT-INS")
               (entdel ent)
               (setq cnt (1+ cnt))
              )
              ((and (setq xd (hvac:xdata-get ent)) (= (hvac:alist-get "TYPE" xd "") "DUCT"))
               (setq gid (hvac:alist-get "GID" xd ""))
               (if (> (strlen gid) 0) (hvac:delete-duct-parts gid "DUCT_INS"))
               (hvac:xdata-update ent '(("INS" . "0")))
               (setq cnt (1+ cnt))
              )
            )
            (setq i (1+ i))
          )
          (princ (strcat "\n[FDBW] 已清理 " (itoa cnt) " 处风管保温层。"))
        )
        (princ "\n[FDBW] 未选中任何风管保温对象。")
      )
    )
    (progn
      (setq ins (getreal "\n输入风管保温厚度(mm, 常规空调30/不采暖房40/室外50) <30>: "))
      (if (or (null ins) (<= ins 0.0)) (setq ins 30.0))
      (princ "\n请选择要加保温的风管中心线 (由 FD/FDS 生成): ")
      (setq ss (ssget '((0 . "LWPOLYLINE"))))
      (if ss
        (progn
          (setq ins-lay (hvac:ensure-layer "H-DUCT-INS" 8 "DASHED" 15))
          (setq i 0 cnt 0)
          (while (< i (sslength ss))
            (setq ent (ssname ss i) xd (hvac:xdata-get ent))
            (if (and xd (= (hvac:alist-get "TYPE" xd "") "DUCT"))
              (progn
                (setq w (atof (hvac:alist-get "W" xd "500")) hw (* 0.5 w))
                (setq gid (hvac:alist-get "GID" xd ""))
                (if (= gid "") (setq gid (hvac:next-duct-gid)))
                ;; 先清除该风管旧保温再重画带圆弧的新保温
                (hvac:delete-duct-parts gid "DUCT_INS")
                (setq ixd (hvac:duct-part-xdata gid "DUCT_INS"))
                (setq pts (mapcar 'hvac:3d0 (hvac:lwpoly-verts ent)) n (length pts))
                (setq trims nil j 1)
                (while (< j (1- n))
                  (setq p0 (nth (1- j) pts) p1 (nth j pts) p2 (nth (1+ j) pts))
                  ;; 仅绘制保温弯头圆弧 (传 lay=nil 不重复绘外壁)
                  (setq trims (append trims (list (hvac:draw-duct-elbow-geom p0 p1 p2 w nil nil ins ins-lay gid))))
                  (setq j (1+ j))
                )
                (setq j 0)
                (while (< j (1- n))
                  (setq seg-s (if (= j 0) (nth 0 pts) (cadr (nth (1- j) trims))))
                  (setq seg-e (if (= j (- n 2)) (nth (1- n) pts) (car (nth j trims))))
                  (if (> (distance seg-s seg-e) 1.0)
                    (progn
                      (setq ang (angle seg-s seg-e)
                            n-l (+ ang (* 0.5 *hvac-pi*))
                            n-r (- ang (* 0.5 *hvac-pi*)))
                      (hvac:make-line (polar seg-s n-l (+ hw ins)) (polar seg-e n-l (+ hw ins)) ins-lay ixd)
                      (hvac:make-line (polar seg-s n-r (+ hw ins)) (polar seg-e n-r (+ hw ins)) ins-lay ixd)
                    )
                  )
                  (setq j (1+ j))
                )
                (hvac:xdata-update ent (list (cons "INS" (itoa (fix ins))) (cons "GID" gid)))
                (setq cnt (1+ cnt))
              )
            )
            (setq i (1+ i))
          )
          (princ (strcat "\n[FDBW] 已为 " (itoa cnt) " 段风管添加 " (itoa (fix ins)) "mm 规范保温层(含弯头圆弧)。"))
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 7: FDLG - 风管立管绘制 (遵循 GB/T 50114-2010 上下方向画法)
;; ----------------------------------------------------------------------------

(defun c:FDLG (/ shape dir w h pt lay hw hh p1 p2 p3 p4 lbl)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Rect Round")
  (setq shape (getkword "\n立风管形状 [矩形(Rect)/圆形(Round)] <Rect>: "))
  (if (null shape) (setq shape "Rect"))
  (initget "Up Down")
  (setq dir (getkword "\n气流立管方向 [向上(Up)/向下(Down)] <Up>: "))
  (if (null dir) (setq dir "Up"))
  (setq w (getreal (strcat "\n输入立管宽W/直径D(mm) <" (itoa (fix *hvac-duct-w*)) ">: ")))
  (if (or (null w) (<= w 0.0)) (setq w *hvac-duct-w*))
  (if (= shape "Rect")
    (progn
      (setq h (getreal (strcat "\n输入立管深H(mm) <" (itoa (fix *hvac-duct-h*)) ">: ")))
      (if (or (null h) (<= h 0.0)) (setq h *hvac-duct-h*))
    )
    (setq h w)
  )
  (setq pt (getpoint "\n指定立风管中心位置: "))
  (if pt
    (progn
      (setq lay (hvac:duct-layer *hvac-duct-sys*))
      (setq hw (* 0.5 w) hh (* 0.5 h))
      (if (= shape "Round")
        (progn
          (hvac:make-circle pt hw lay
            (list '("TYPE" . "DUCT_RISER") (cons "SYS" *hvac-duct-sys*)
                  (cons "W" (itoa (fix w))) (cons "H" (itoa (fix w))) (cons "DIR" dir)))
          (hvac:make-line (polar pt (* 0.25 *hvac-pi*) hw) (polar pt (* 1.25 *hvac-pi*) hw) lay nil)
          (if (= dir "Down")
            (hvac:make-line (polar pt (* 0.75 *hvac-pi*) hw) (polar pt (* 1.75 *hvac-pi*) hw) lay nil)
          )
        )
        (progn
          (setq p1 (list (- (car pt) hw) (- (cadr pt) hh) 0.0)
                p2 (list (+ (car pt) hw) (- (cadr pt) hh) 0.0)
                p3 (list (+ (car pt) hw) (+ (cadr pt) hh) 0.0)
                p4 (list (- (car pt) hw) (+ (cadr pt) hh) 0.0))
          (hvac:make-lwpoly (list p1 p2 p3 p4) T lay 0.0
            (list '("TYPE" . "DUCT_RISER") (cons "SYS" *hvac-duct-sys*)
                  (cons "W" (itoa (fix w))) (cons "H" (itoa (fix h))) (cons "DIR" dir)))
          (if (= dir "Up")
            (hvac:make-solid p1 p2 p3 p3 lay nil)
            (progn
              (hvac:make-line p1 p3 lay nil)
              (hvac:make-line p2 p4 lay nil)
            )
          )
        )
      )
      (setq lbl (strcat *hvac-duct-sys* "立 "
                        (if (= shape "Round") (strcat "%%c" (itoa (fix w)))
                          (strcat (itoa (fix w)) "x" (itoa (fix h))))))
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (hvac:make-text (list (car pt) (- (cadr pt) hh (* 1.2 (hvac:th))))
                      lbl (hvac:th) 0.0 "H-ANNO" "C" nil)
      (princ "\n[FDLG] 立风管绘制完成。")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 8: FDRG - 波纹软风管绘制 (连接静压箱/风机盘管与风口)
;; ----------------------------------------------------------------------------

(defun c:FDRG (/ dia p1 p2 lay len n step i ang n-l n-r c-pt pt-l pt-r pts-l pts-r amp)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq dia (getreal "\n输入软风管直径(mm) <200>: "))
  (if (or (null dia) (<= dia 0.0)) (setq dia 200.0))
  (setq p1 (getpoint "\n指定软风管起点: "))
  (if p1 (setq p2 (getpoint p1 "\n指定软风管终点: ")))
  (if (and p1 p2 (> (distance p1 p2) 10.0))
    (progn
      (setq lay (hvac:duct-layer *hvac-duct-sys*))
      (setq len (distance p1 p2) ang (angle p1 p2))
      (setq n-l (+ ang (* 0.5 *hvac-pi*)) n-r (- ang (* 0.5 *hvac-pi*)))
      (setq step (max 35.0 (* 0.22 dia)))
      (setq n (max 4 (fix (/ len step))))
      (setq step (/ len (float n)))
      (setq amp (* 0.14 dia))
      (setq pts-l nil pts-r nil i 0)
      (while (<= i n)
        (setq c-pt (polar p1 ang (* i step)))
        (setq pt-l (polar c-pt n-l (+ (* 0.5 dia) (if (= (rem i 2) 0) amp (- amp)))))
        (setq pt-r (polar c-pt n-r (+ (* 0.5 dia) (if (= (rem i 2) 0) amp (- amp)))))
        (setq pts-l (cons pt-l pts-l) pts-r (cons pt-r pts-r))
        (if (and (> i 0) (< i n) (= (rem i 2) 0))
          (hvac:make-line pt-l pt-r lay nil)
        )
        (setq i (1+ i))
      )
      (hvac:make-lwpoly (reverse pts-l) nil lay 0.0 nil)
      (hvac:make-lwpoly (reverse pts-r) nil lay 0.0 nil)
      (hvac:make-line p1 p2 (hvac:ensure-layer "H-DUCT-CEN" 9 "CENTER" 13)
        (list '("TYPE" . "FLEXDUCT") (cons "SYS" *hvac-duct-sys*) (cons "W" (itoa (fix dia)))))
      (princ (strcat "\n[FDRG] 波纹软风管绘制完成，长度 " (hvac:num-str (/ len 1000.0) 2) " m。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 9: FDFW - 风管局部翻弯绕梁避让
;; ----------------------------------------------------------------------------

(defun c:FDFW (/ dir dz w p1 p2 ang lay hw len off1 off2)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Up Down")
  (setq dir (getkword "\n翻弯方向 [上翻(Up)/下翻(Down)] <Down>: "))
  (if (null dir) (setq dir "Down"))
  (setq dz (getreal "\n翻弯高度差(m) <0.40>: "))
  (if (or (null dz) (<= dz 0.0)) (setq dz 0.40))
  (setq w (getreal (strcat "\n风管宽度(mm) <" (itoa (fix *hvac-duct-w*)) ">: ")))
  (if (or (null w) (<= w 0.0)) (setq w *hvac-duct-w*))
  (setq p1 (getpoint "\n指定翻弯起始中心点: "))
  (if p1 (setq p2 (getpoint p1 "\n指定翻弯结束中心点: ")))
  (if (and p1 p2 (> (distance p1 p2) 100.0))
    (progn
      (setq ang (angle p1 p2) len (distance p1 p2) hw (* 0.5 w))
      (setq lay (hvac:duct-layer *hvac-duct-sys*))
      (setq off1 (min (* 0.2 len) 200.0) off2 (- len off1))
      (hvac:draw-duct-seg-walls p1 p2 hw lay 0.0 nil nil)
      (hvac:draw-duct-cap p1 ang hw lay nil)
      (hvac:draw-duct-cap (polar p1 ang off1) ang hw lay nil)
      (hvac:draw-duct-cap (polar p1 ang off2) ang hw lay nil)
      (hvac:draw-duct-cap p2 ang hw lay nil)
      (hvac:make-line (polar p1 (+ ang (* 0.5 *hvac-pi*)) hw)
                      (polar (polar p1 ang off1) (- ang (* 0.5 *hvac-pi*)) hw) lay nil)
      (hvac:make-line (polar (polar p1 ang off2) (+ ang (* 0.5 *hvac-pi*)) hw)
                      (polar p2 (- ang (* 0.5 *hvac-pi*)) hw) lay nil)
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (hvac:make-text
        (polar (hvac:midpt p1 p2) (+ (hvac:readable-ang ang) (* 0.5 *hvac-pi*)) (+ hw (* 0.6 (hvac:th))))
        (strcat (if (= dir "Up") "上翻" "下翻") (hvac:num-str dz 2) "m")
        (hvac:th) (hvac:readable-ang ang) "H-ANNO" "C" nil
      )
      (princ "\n[FDFW] 风管局部翻弯绘制完成。")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 10: FDJY - 一键绘制暖通消声静压箱
;; ----------------------------------------------------------------------------

(defun c:FDJY (/ w l h pt ang lay ins-lay hw hl)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq l (getreal "\n静压箱长度 L(mm) <1200>: "))
  (if (or (null l) (<= l 0.0)) (setq l 1200.0))
  (setq w (getreal "\n静压箱宽度 W(mm) <800>: "))
  (if (or (null w) (<= w 0.0)) (setq w 800.0))
  (setq h (getreal "\n静压箱高度 H(mm) <600>: "))
  (if (or (null h) (<= h 0.0)) (setq h 600.0))
  (setq pt (getpoint "\n指定静压箱中心插入点: "))
  (if pt
    (progn
      (setq ang (getangle pt "\n指定静压箱朝向角度 <0>: "))
      (if (null ang) (setq ang 0.0))
      (setq lay (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35))
      (setq ins-lay (hvac:ensure-layer "H-DUCT-INS" 8 "DASHED" 15))
      (hvac:make-rect-cen pt l w ang lay 0.0
        (list '("TYPE" . "EQUIP") '("SUB" . "PLENUM") '("NAME" . "消声静压箱")
              (cons "SPEC" (strcat (itoa (fix l)) "x" (itoa (fix w)) "x" (itoa (fix h))))))
      (hvac:make-rect-cen pt (- l 100.0) (- w 100.0) ang ins-lay 0.0 nil)
      (setq hl (* 0.5 (- l 100.0)) hw (* 0.5 (- w 100.0)))
      (hvac:make-line (hvac:rot-pt (list (- hl) (- hw)) pt ang)
                      (hvac:rot-pt (list hl hw) pt ang) ins-lay nil)
      (hvac:make-line (hvac:rot-pt (list (- hl) hw) pt ang)
                      (hvac:rot-pt (list hl (- hw)) pt ang) ins-lay nil)
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (hvac:make-text pt (strcat "静压箱 " (itoa (fix l)) "x" (itoa (fix w)) "x" (itoa (fix h)))
                      (* 0.85 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "MC" nil)
      (princ "\n[FDJY] 消声静压箱绘制完成。")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 11: FDFL - 风管标准模数法兰分节线 (1200mm / 1500mm)
;; ----------------------------------------------------------------------------

(defun c:FDFL (/ mod w p1 p2 ang len lay dist cnt pt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq mod (getreal "\n输入风管单节标准长度模数(mm, 镀锌板常用1200/1500) <1200>: "))
  (if (or (null mod) (<= mod 100.0)) (setq mod 1200.0))
  (setq w (getreal (strcat "\n输入风管宽度 W(mm) <" (itoa (fix *hvac-duct-w*)) ">: ")))
  (if (or (null w) (<= w 0.0)) (setq w *hvac-duct-w*))
  (setq p1 (getpoint "\n指定风管段起点中心: "))
  (if p1 (setq p2 (getpoint p1 "\n指定风管段终点中心: ")))
  (if (and p1 p2 (> (distance p1 p2) mod))
    (progn
      (setq ang (angle p1 p2) len (distance p1 p2))
      (setq lay (hvac:duct-layer *hvac-duct-sys*))
      (setq dist mod cnt 0)
      (while (< dist (- len 100.0))
        (setq pt (polar p1 ang dist))
        (hvac:draw-duct-cap (polar pt ang -12.0) ang (+ (* 0.5 w) 25.0) lay nil)
        (hvac:draw-duct-cap (polar pt ang  12.0) ang (+ (* 0.5 w) 25.0) lay nil)
        (setq dist (+ dist mod) cnt (1+ cnt))
      )
      (princ (strcat "\n[FDFL] 已按 " (itoa (fix mod)) "mm 模数生成 " (itoa cnt) " 处法兰分节线。"))
    )
    (princ "\n[FDFL] 风管段长度小于单节模数，无需分节。")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 12: FDED - 风管工程属性编辑(同步重绘外壁/切换图层)与风管刷
;; ----------------------------------------------------------------------------

(defun hvac:rebuild-duct-from-ent (ent new-sys new-shape new-w new-h new-el new-q new-ins / xd gid pts)
  (setq xd (hvac:xdata-get ent))
  (setq gid (if xd (hvac:alist-get "GID" xd "") ""))
  (setq pts (mapcar 'hvac:3d0 (hvac:lwpoly-verts ent)))
  (if (and (>= (length pts) 2) (> (strlen gid) 0))
    (progn
      (hvac:delete-duct-parts gid nil)
      (entdel ent)
      (hvac:draw-duct-run pts new-sys new-shape new-w new-h new-el new-q new-ins T nil)
      T
    )
    (progn
      (hvac:xdata-update ent
        (list (cons "SYS" (strcase new-sys)) (cons "SHAPE" (strcase new-shape))
              (cons "W" (itoa (fix new-w))) (cons "H" (itoa (fix new-h)))
              (cons "EL" (hvac:num-str new-el 2)) (cons "Q" (itoa (fix new-q)))
              (cons "INS" (itoa (fix new-ins)))))
      nil
    )
  )
)

(defun c:FDED (/ ent xd sys shape w h el q ins mode target-ss i te rebuilt txd)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq ent (car (entsel "\n请点选风管中心线 (由 FD/FDS 绘制): ")))
  (if ent
    (progn
      (setq xd (hvac:xdata-get ent))
      (if (and xd (= (hvac:alist-get "TYPE" xd "") "DUCT"))
        (progn
          (setq sys   (hvac:alist-get "SYS" xd "SF")
                shape (hvac:alist-get "SHAPE" xd "RECT")
                w     (hvac:alist-get "W" xd "800")
                h     (hvac:alist-get "H" xd "400")
                el    (hvac:alist-get "EL" xd "3.20")
                q     (hvac:alist-get "Q" xd "5000")
                ins   (hvac:alist-get "INS" xd "0"))
          (princ (strcat "\n当前风管属性: 系统=" sys " 形状=" shape " 尺寸=" w "x" h
                         " 标高=+" el "m 风量=" q "m3/h 保温=" ins "mm"))
          (initget "Edit Brush")
          (setq mode (getkword "\n操作选项 [编辑属性并同步重绘(Edit)/属性刷给其他风管(Brush)] <Edit>: "))
          (if (= mode "Brush")
            (progn
              (princ "\n请选择要刷入相同属性的目标风管中心线: ")
              (setq target-ss (ssget '((0 . "LWPOLYLINE"))))
              (if target-ss
                (progn
                  (setq i 0)
                  (while (< i (sslength target-ss))
                    (setq te (ssname target-ss i) txd (hvac:xdata-get te))
                    (if (and txd (= (hvac:alist-get "TYPE" txd "") "DUCT"))
                      (hvac:rebuild-duct-from-ent te sys shape (atof w) (atof h) (atof el) (atof q) (atof ins))
                      (hvac:xdata-set te xd)
                    )
                    (setq i (1+ i))
                  )
                  (princ (strcat "\n[FDED] 已将风管属性与规格同步刷入 " (itoa (sslength target-ss)) " 条风管。"))
                )
              )
            )
            (progn
              (setq sys (getstring (strcat "\n新系统代号 <" sys ">: ")))
              (if (= sys "") (setq sys (hvac:alist-get "SYS" xd "SF")))
              (setq w (getstring (strcat "\n新宽度W(mm) <" w ">: ")))
              (if (= w "") (setq w (hvac:alist-get "W" xd "800")))
              (setq h (getstring (strcat "\n新高度H(mm) <" h ">: ")))
              (if (= h "") (setq h (hvac:alist-get "H" xd "400")))
              (setq el (getstring (strcat "\n新标高(m) <" el ">: ")))
              (if (= el "") (setq el (hvac:alist-get "EL" xd "3.20")))
              (setq q (getstring (strcat "\n新风量(m3/h) <" q ">: ")))
              (if (= q "") (setq q (hvac:alist-get "Q" xd "5000")))
              (setq rebuilt (hvac:rebuild-duct-from-ent ent (strcase sys) shape
                              (max 100.0 (atof w)) (max 100.0 (atof h))
                              (atof el) (max 0.0 (atof q)) (atof ins)))
              (princ (if rebuilt
                       "\n[FDED] 风管属性已更新，并已按新尺寸/系统图层自动重绘双线外壁。"
                       "\n[FDED] 旧版风管 XDATA 属性已更新。"))
            )
          )
        )
        (princ "\n[FDED] 所选实体未包含风管属性数据。")
      )
    )
  )
  (hvac:end-cmd)
)

(princ)
