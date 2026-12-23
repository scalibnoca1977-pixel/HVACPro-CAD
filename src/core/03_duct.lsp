;;; ============================================================================
;;; HVACPro - 03_duct.lsp
;;; 空调与通风风管系统绘图模块 (12个核心命令)
;;; 命令: FD, FDS, FDWT, FDST, FDBJ, FDBW, FDLG, FDRG, FDFW, FDJY, FDFL, FDED
;;; 全部采用原生 DXF 实体 (LWPOLYLINE/LINE/ARC) + HVACPRO XDATA，无代理对象兼容全版本
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 核心几何引擎: 根据中心线顶点列表绘制规范双线风管 (自动计算圆弧弯头与端头封口)
;; ----------------------------------------------------------------------------

(defun hvac:duct-xdata (sys shape w h el q ins)
  (list
    (cons "TYPE" "DUCT")
    (cons "SYS"  (strcase sys))
    (cons "SHAPE" (strcase shape))
    (cons "W"    (itoa (fix w)))
    (cons "H"    (itoa (fix h)))
    (cons "EL"   (hvac:num-str el 2))
    (cons "Q"    (itoa (fix q)))
    (cons "INS"  (itoa (fix ins)))
  )
)

(defun hvac:draw-duct-seg-walls (p1 p2 hw lay ins ins-lay / ang n-l n-r l1 l2 r1 r2 il1 il2 ir1 ir2)
  (setq ang (angle p1 p2))
  (setq n-l (+ ang (* 0.5 *hvac-pi*))
        n-r (- ang (* 0.5 *hvac-pi*)))
  (setq l1 (polar p1 n-l hw) l2 (polar p2 n-l hw)
        r1 (polar p1 n-r hw) r2 (polar p2 n-r hw))
  (hvac:make-line l1 l2 lay nil)
  (hvac:make-line r1 r2 lay nil)
  (if (and ins (> ins 0.0))
    (progn
      (setq il1 (polar p1 n-l (+ hw ins)) il2 (polar p2 n-l (+ hw ins))
            ir1 (polar p1 n-r (+ hw ins)) ir2 (polar p2 n-r (+ hw ins)))
      (hvac:make-line il1 il2 ins-lay nil)
      (hvac:make-line ir1 ir2 ins-lay nil)
    )
  )
)

(defun hvac:draw-duct-cap (pt ang hw lay / p-l p-r)
  (setq p-l (polar pt (+ ang (* 0.5 *hvac-pi*)) hw)
        p-r (polar pt (- ang (* 0.5 *hvac-pi*)) hw))
  (hvac:make-line p-l p-r lay nil)
)

(defun hvac:draw-duct-elbow-geom (p0 p1 p2 w lay cen-lay ins ins-lay /
                                  a1 a2 v1x v1y v2x v2y len1 len2 cross dot
                                  theta half-t rc tdist max-t bis-ang cen-pt
                                  r-in r-out t1 t2 ang-c1 ang-c2 a-start a-end hw)
  ;; 返回 (t1 t2) 分别为前段终点与后段起点；若共线或过短则返回 (p1 p1)
  (setq hw (* 0.5 (float w)))
  (setq len1 (distance p0 p1) len2 (distance p1 p2))
  (if (or (< len1 1.0) (< len2 1.0))
    (list p1 p1)
    (progn
      ;; u1: p1->p0 单位向量; u2: p1->p2 单位向量
      (setq v1x (/ (- (car p0) (car p1)) len1)
            v1y (/ (- (cadr p0) (cadr p1)) len1)
            v2x (/ (- (car p2) (car p1)) len2)
            v2y (/ (- (cadr p2) (cadr p1)) len2))
      (setq dot (hvac:clamp (+ (* v1x v2x) (* v1y v2y)) -1.0 1.0))
      (setq cross (- (* v1x v2y) (* v1y v2x)))
      ;; 夹角 theta = acos(dot), 当 theta 接近 pi (共线) 或过小则不画圆弧弯头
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
            ;; 空间太小退化为斜切弯头
            (list p1 p1)
            (progn
              (setq t1 (list (+ (car p1) (* v1x tdist)) (+ (cadr p1) (* v1y tdist)) 0.0))
              (setq t2 (list (+ (car p1) (* v2x tdist)) (+ (cadr p1) (* v2y tdist)) 0.0))
              ;; 角平分线方向
              (setq bis-ang (angle '(0.0 0.0) (list (+ v1x v2x) (+ v1y v2y))))
              (setq cen-pt (polar p1 bis-ang (/ rc (sin half-t))))
              (setq r-in (- rc hw) r-out (+ rc hw))
              (setq ang-c1 (angle cen-pt t1)
                    ang-c2 (angle cen-pt t2))
              ;; 依据叉积方向确定逆时针起止角
              (if (> cross 0.0)
                (setq a-start ang-c2 a-end ang-c1)
                (setq a-start ang-c1 a-end ang-c2)
              )
              (hvac:make-arc cen-pt r-in a-start a-end lay nil)
              (hvac:make-arc cen-pt r-out a-start a-end lay nil)
              (if cen-lay (hvac:make-arc cen-pt rc a-start a-end cen-lay nil))
              ;; 弯头两端法兰接缝线
              (hvac:make-line (polar cen-pt ang-c1 r-in) (polar cen-pt ang-c1 r-out) lay nil)
              (hvac:make-line (polar cen-pt ang-c2 r-in) (polar cen-pt ang-c2 r-out) lay nil)
              ;; 可选保温外弧/内弧
              (if (and ins (> ins 0.0))
                (progn
                  (if (> (- r-in ins) 10.0)
                    (hvac:make-arc cen-pt (- r-in ins) a-start a-end ins-lay nil)
                  )
                  (hvac:make-arc cen-pt (+ r-out ins) a-start a-end ins-lay nil)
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

(defun hvac:draw-duct-run (pts sys shape w h el q ins draw-cen auto-label /
                           lay cen-lay ins-lay hw n i trims p0 p1 p2
                           seg-s seg-e xd cen-ent mid-pt ang lbl)
  (setq lay (hvac:duct-layer sys))
  (setq cen-lay (if draw-cen (hvac:ensure-layer "H-DUCT-CEN" 9 "CENTER" 13) nil))
  (setq ins-lay (if (> ins 0.0) (hvac:ensure-layer "H-DUCT-INS" 8 "DASHED" 15) nil))
  (setq hw (* 0.5 (float w)))
  (setq n (length pts))
  (if (< n 2)
    nil
    (progn
      ;; 1. 写入带完整工程属性 XDATA 的中心多段线 (供统计 CLFG 和标注 FDBZ 直接读取)
      (setq xd (hvac:duct-xdata sys shape w h el q ins))
      (setq cen-ent (hvac:make-lwpoly pts nil (if cen-lay cen-lay lay) 0.0 xd))

      ;; 2. 预计算每个拐点的切点裁剪对
      (setq trims nil i 1)
      (while (< i (1- n))
        (setq p0 (nth (1- i) pts) p1 (nth i pts) p2 (nth (1+ i) pts))
        (setq trims (append trims (list (hvac:draw-duct-elbow-geom p0 p1 p2 w lay nil ins ins-lay))))
        (setq i (1+ i))
      )

      ;; 3. 绘制每一段直风管外壁与保温线
      (setq i 0)
      (while (< i (1- n))
        (setq seg-s (if (= i 0) (nth 0 pts) (cadr (nth (1- i) trims))))
        (setq seg-e (if (= i (- n 2)) (nth (1- n) pts) (car (nth i trims))))
        (if (> (distance seg-s seg-e) 1.0)
          (hvac:draw-duct-seg-walls seg-s seg-e hw lay ins ins-lay)
        )
        (setq i (1+ i))
      )

      ;; 4. 起止端头封口线
      (hvac:draw-duct-cap (nth 0 pts) (angle (nth 0 pts) (nth 1 pts)) hw lay)
      (hvac:draw-duct-cap (nth (1- n) pts) (angle (nth (- n 2) pts) (nth (1- n) pts)) hw lay)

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
;; 命令 1: FD - 智能绘制双线矩形/圆形风管 (支持 DCL 设置参数 + 连续选点自动弯头)
;; ----------------------------------------------------------------------------

(defun c:FD (/ dcl-id res sys-list sys-idx shape-idx draw-cen auto-lbl pts p1 pt)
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
                     " 标高+" (hvac:num-str *hvac-duct-el* 2) "m"))
      (setq p1 (getpoint "\n指定风管起点: "))
      (if p1
        (progn
          (setq pts (list (hvac:3d0 p1)))
          (while (setq pt (getpoint (last pts) "\n指定下一点 [回车结束]: "))
            (setq pts (append pts (list (hvac:3d0 pt))))
            (grdraw (nth (- (length pts) 2) pts) (last pts) 3 1)
          )
          (redraw)
          (if (>= (length pts) 2)
            (progn
              (hvac:draw-duct-run pts *hvac-duct-sys* *hvac-duct-shape*
                                  *hvac-duct-w* *hvac-duct-h* *hvac-duct-el*
                                  *hvac-duct-q* *hvac-duct-ins* draw-cen auto-lbl)
              (princ (strcat "\n[FD] 绘制完成，中心线总长: "
                             (hvac:num-str (/ (hvac:poly-length pts nil) 1000.0) 2) " m"))
            )
          )
        )
      )
      (hvac:end-cmd)
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 2: FDS - 单线中心线批量转双线风管
;; ----------------------------------------------------------------------------

(defun c:FDS (/ ss i ent ed etype pts cnt w h sys)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq sys (getstring (strcat "\n输入风管系统代号(SF/HF/XF/PF/PY/BF/JY) <" *hvac-duct-sys* ">: ")))
  (if (> (strlen sys) 0) (setq *hvac-duct-sys* (strcase sys)))
  (setq w (getreal (strcat "\n输入风管宽度 W(mm) <" (itoa (fix *hvac-duct-w*)) ">: ")))
  (if (and w (> w 0.0)) (setq *hvac-duct-w* w))
  (setq h (getreal (strcat "\n输入风管高度 H(mm) <" (itoa (fix *hvac-duct-h*)) ">: ")))
  (if (and h (> h 0.0)) (setq *hvac-duct-h* h))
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
            (hvac:draw-duct-run pts *hvac-duct-sys* "RECT" *hvac-duct-w* *hvac-duct-h*
                                *hvac-duct-el* *hvac-duct-q* *hvac-duct-ins* T nil)
            (entdel ent)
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
;; 命令 3: FDWT - 绘制标准圆弧风管弯头 (带可选导流叶片)
;; ----------------------------------------------------------------------------

(defun c:FDWT (/ p1 p2 p3 w lay vane-ans r-mid cen-pt a1 a2)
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
                                 0.0 nil)
      (if (= vane-ans "Yes")
        (progn
          ;; 在中心线位置加两条等分导流叶片弧提示
          (hvac:draw-duct-elbow-geom (hvac:3d0 p1) (hvac:3d0 p2) (hvac:3d0 p3)
                                     (* 0.35 *hvac-duct-w*) (hvac:ensure-layer "H-DUCT-INS" 8 "DASHED" 15)
                                     nil 0.0 nil)
        )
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
      ;; 主管左/右直壁与端头法兰
      (setq p-l1 (hvac:rot-pt (list (- l-stub) hw-m) p-cen ang)
            p-l2 (hvac:rot-pt (list l-stub hw-m) p-cen ang)
            p-r1 (hvac:rot-pt (list (- l-stub) (- hw-m)) p-cen ang)
            p-r2 (hvac:rot-pt (list l-stub (- hw-m)) p-cen ang))
      ;; 上侧开支管口 (左翼 + 右翼 + 支管侧壁 + 支管端头)
      (hvac:make-line p-l1 (hvac:rot-pt (list (- hw-b) hw-m) p-cen ang) lay nil)
      (hvac:make-line (hvac:rot-pt (list hw-b hw-m) p-cen ang) p-l2 lay nil)
      (setq b1 (hvac:rot-pt (list (- hw-b) hw-m) p-cen ang)
            b2 (hvac:rot-pt (list (- hw-b) (+ hw-m 250.0)) p-cen ang)
            b3 (hvac:rot-pt (list hw-b (+ hw-m 250.0)) p-cen ang)
            b4 (hvac:rot-pt (list hw-b hw-m) p-cen ang))
      (hvac:make-lwpoly (list b1 b2 b3 b4) nil lay 0.0 nil)
      ;; 导流斜角喉口
      (hvac:make-line (hvac:rot-pt (list (- (- hw-b) 80.0) hw-m) p-cen ang)
                      (hvac:rot-pt (list (- hw-b) (+ hw-m 80.0)) p-cen ang) lay nil)
      ;; 下侧: 三通封闭，四通开对称支管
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
      ;; 主管两头端线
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
  ;; 按规范 15°~30° 扩散角推荐长度 L = max(300, 2.5 * |W1-W2|)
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
      ;; 天圆地方内部折棱示意线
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
;; 命令 6: FDBW - 风管一键添加 / 删除保温层
;; ----------------------------------------------------------------------------

(defun c:FDBW (/ mode ins ss i ent xd pts w hw ins-lay seg j p1 p2 ang n-l n-r cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Add Del")
  (setq mode (getkword "\n风管保温操作 [添加保温(Add)/删除保温层(Del)] <Add>: "))
  (if (null mode) (setq mode "Add"))
  (if (= mode "Del")
    (progn
      (setq ss (ssget "X" '((8 . "H-DUCT-INS"))))
      (if ss
        (progn
          (setq i 0)
          (while (< i (sslength ss)) (entdel (ssname ss i)) (setq i (1+ i)))
          (princ (strcat "\n[FDBW] 已删除 " (itoa (sslength ss)) " 条风管保温线。"))
        )
        (princ "\n[FDBW] 当前图中未找到风管保温图层 (H-DUCT-INS) 实体。")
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
                (setq pts (hvac:lwpoly-verts ent) j 0)
                (while (< j (1- (length pts)))
                  (setq p1 (nth j pts) p2 (nth (1+ j) pts) ang (angle p1 p2))
                  (setq n-l (+ ang (* 0.5 *hvac-pi*)) n-r (- ang (* 0.5 *hvac-pi*)))
                  (hvac:make-line (polar p1 n-l (+ hw ins)) (polar p2 n-l (+ hw ins)) ins-lay nil)
                  (hvac:make-line (polar p1 n-r (+ hw ins)) (polar p2 n-r (+ hw ins)) ins-lay nil)
                  (setq j (1+ j))
                )
                (hvac:xdata-update ent (list (cons "INS" (itoa (fix ins)))))
                (setq cnt (1+ cnt))
              )
            )
            (setq i (1+ i))
          )
          (princ (strcat "\n[FDBW] 已为 " (itoa cnt) " 段风管添加 " (itoa (fix ins)) "mm 保温层。"))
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
            ;; 国标向上风管: 对角实心半三角形
            (hvac:make-solid p1 p2 p3 p3 lay nil)
            ;; 国标向下风管: 对角双交叉线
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
        ;; 波纹横筋线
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
      ;; 绘制翻弯管段双外壁 + 规范折弯立面投影双竖线
      (hvac:draw-duct-seg-walls p1 p2 hw lay 0.0 nil)
      (hvac:draw-duct-cap p1 ang hw lay)
      (hvac:draw-duct-cap (polar p1 ang off1) ang hw lay)
      (hvac:draw-duct-cap (polar p1 ang off2) ang hw lay)
      (hvac:draw-duct-cap p2 ang hw lay)
      ;; 翻弯折角示意斜线
      (hvac:make-line (polar p1 (+ ang (* 0.5 *hvac-pi*)) hw)
                      (polar (polar p1 ang off1) (- ang (* 0.5 *hvac-pi*)) hw) lay nil)
      (hvac:make-line (polar (polar p1 ang off2) (+ ang (* 0.5 *hvac-pi*)) hw)
                      (polar p2 (- ang (* 0.5 *hvac-pi*)) hw) lay nil)
      ;; 自动标注翻弯方向与高度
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
;; 命令 10: FDJY - 一键绘制暖通消声静压箱 (对标董师傅设计助手)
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
      ;; 外箱体 + 内衬吸声保温层双框
      (hvac:make-rect-cen pt l w ang lay 0.0
        (list '("TYPE" . "EQUIP") '("SUB" . "PLENUM") '("NAME" . "消声静压箱")
              (cons "SPEC" (strcat (itoa (fix l)) "x" (itoa (fix w)) "x" (itoa (fix h))))))
      (hvac:make-rect-cen pt (- l 100.0) (- w 100.0) ang ins-lay 0.0 nil)
      ;; 内部斜向消声折板与对角线
      (setq hl (* 0.5 (- l 100.0)) hw (* 0.5 (- w 100.0)))
      (hvac:make-line (hvac:rot-pt (list (- hl) (- hw)) pt ang)
                      (hvac:rot-pt (list hl hw) pt ang) ins-lay nil)
      (hvac:make-line (hvac:rot-pt (list (- hl) hw) pt ang)
                      (hvac:rot-pt (list hl (- hw)) pt ang) ins-lay nil)
      ;; 标注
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
        ;; 双法兰外翻边线 (单侧突出 25mm)
        (hvac:draw-duct-cap (polar pt ang -12.0) ang (+ (* 0.5 w) 25.0) lay)
        (hvac:draw-duct-cap (polar pt ang  12.0) ang (+ (* 0.5 w) 25.0) lay)
        (setq dist (+ dist mod) cnt (1+ cnt))
      )
      (princ (strcat "\n[FDFL] 已按 " (itoa (fix mod)) "mm 模数生成 " (itoa cnt) " 处法兰分节线。"))
    )
    (princ "\n[FDFL] 风管段长度小于单节模数，无需分节。")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 12: FDED - 风管工程属性查询、编辑与风管刷
;; ----------------------------------------------------------------------------

(defun c:FDED (/ ent xd sys w h el q mode target-ss i te)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq ent (car (entsel "\n请点选风管中心线 (由 FD/FDS 绘制): ")))
  (if ent
    (progn
      (setq xd (hvac:xdata-get ent))
      (if (and xd (= (hvac:alist-get "TYPE" xd "") "DUCT"))
        (progn
          (setq sys (hvac:alist-get "SYS" xd "SF")
                w   (hvac:alist-get "W" xd "800")
                h   (hvac:alist-get "H" xd "400")
                el  (hvac:alist-get "EL" xd "3.20")
                q   (hvac:alist-get "Q" xd "5000"))
          (princ (strcat "\n当前风管属性: 系统=" sys " 尺寸=" w "x" h " 标高=+" el "m 风量=" q "m3/h"))
          (initget "Edit Brush")
          (setq mode (getkword "\n操作选项 [编辑属性(Edit)/属性刷给其他风管(Brush)] <Edit>: "))
          (if (= mode "Brush")
            (progn
              (princ "\n请选择要刷入相同属性的目标风管中心线: ")
              (setq target-ss (ssget '((0 . "LWPOLYLINE"))))
              (if target-ss
                (progn
                  (setq i 0)
                  (while (< i (sslength target-ss))
                    (setq te (ssname target-ss i))
                    (hvac:xdata-set te xd)
                    (setq i (1+ i))
                  )
                  (princ (strcat "\n[FDED] 已将风管属性刷入 " (itoa (sslength target-ss)) " 条风管。"))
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
              (hvac:xdata-update ent
                (list (cons "SYS" (strcase sys)) (cons "W" w) (cons "H" h)
                      (cons "EL" el) (cons "Q" q)))
              (princ "\n[FDED] 风管工程属性已更新。")
            )
          )
        )
        (princ "\n[FDED] 所选实体未包含 HVACPro 风管属性数据。")
      )
    )
  )
  (hvac:end-cmd)
)

(princ)
