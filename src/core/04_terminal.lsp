;;; ============================================================================
;;; HVACPro - 04_terminal.lsp
;;; 风口、风阀与末端设备布置模块 (8个核心命令)
;;; 命令: FK, FKJB, FVAL, FP, FJ, SBJC, PYAN, FKLG
;;; 严格遵循 GB/T 50114-2010 与 20K607 暖通图例标准
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 核心图例绘制函数: 9种国标常用风口
;; ----------------------------------------------------------------------------

(defun hvac:draw-diffuser-geom (pt dtype w h ang q / lay hw hh p1 p2 p3 p4 xd)
  ;; dtype: "SQ"(方形散流器) "DL"(双层百叶) "SL"(单层百叶) "SLOT"(条形风口)
  ;;        "RAIN"(防雨百叶) "GRAV"(自垂百叶) "SWIRL"(旋流风口) "PYK"(排烟口) "JYK"(加压送风口)
  (setq lay (hvac:ensure-layer "H-DIFF" 4 "Continuous" 25))
  (setq hw (* 0.5 (float w)) hh (* 0.5 (float h)))
  (setq xd (list '("TYPE" . "DIFF") (cons "SUB" dtype)
                 (cons "W" (itoa (fix w))) (cons "H" (itoa (fix h)))
                 (cons "Q" (itoa (fix q)))))
  (cond
    ((= dtype "SWIRL")
     ;; 旋流风口: 圆形外框 + 放射叶片
     (hvac:make-circle pt hw lay xd)
     (hvac:make-circle pt (* 0.35 hw) lay nil)
     (hvac:make-line (polar pt 0.0 (* 0.35 hw)) (polar pt 0.0 hw) lay nil)
     (hvac:make-line (polar pt (* 0.5 *hvac-pi*) (* 0.35 hw)) (polar pt (* 0.5 *hvac-pi*) hw) lay nil)
     (hvac:make-line (polar pt *hvac-pi* (* 0.35 hw)) (polar pt *hvac-pi* hw) lay nil)
     (hvac:make-line (polar pt (* 1.5 *hvac-pi*) (* 0.35 hw)) (polar pt (* 1.5 *hvac-pi*) hw) lay nil)
    )
    ((= dtype "SQ")
     ;; 方形散流器: 外框 + 内部三圈同心框 + 四角对角线
     (hvac:make-rect-cen pt w h ang lay 0.0 xd)
     (hvac:make-rect-cen pt (* 0.68 w) (* 0.68 h) ang lay 0.0 nil)
     (hvac:make-rect-cen pt (* 0.36 w) (* 0.36 h) ang lay 0.0 nil)
     (hvac:make-line (hvac:rot-pt (list (- hw) (- hh)) pt ang)
                     (hvac:rot-pt (list hw hh) pt ang) lay nil)
     (hvac:make-line (hvac:rot-pt (list (- hw) hh) pt ang)
                     (hvac:rot-pt (list hw (- hh)) pt ang) lay nil)
    )
    ((or (= dtype "PYK") (= dtype "JYK"))
     ;; 排烟口 / 加压送风口: 矩形框 + 交叉线 + 实心角标 + 文字代号
     (hvac:make-rect-cen pt w h ang (hvac:ensure-layer "H-VALVE" 1 "Continuous" 25) 0.0 xd)
     (hvac:make-line (hvac:rot-pt (list (- hw) (- hh)) pt ang)
                     (hvac:rot-pt (list hw hh) pt ang) "H-VALVE" nil)
     (hvac:make-line (hvac:rot-pt (list (- hw) hh) pt ang)
                     (hvac:rot-pt (list hw (- hh)) pt ang) "H-VALVE" nil)
     (hvac:make-solid
       (hvac:rot-pt (list (- hw) (- hh)) pt ang)
       (hvac:rot-pt (list 0.0 (- hh)) pt ang)
       (hvac:rot-pt (list (- hw) 0.0) pt ang) nil "H-VALVE" nil)
     (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
     (hvac:make-text pt (if (= dtype "PYK") "PYK" "JYK") (* 0.65 (hvac:th))
                     (hvac:readable-ang ang) "H-ANNO" "MC" nil)
    )
    ((= dtype "SLOT")
     ;; 条形风口: 细长双线 + 中间缝隙线
     (hvac:make-rect-cen pt w h ang lay 0.0 xd)
     (hvac:make-line (hvac:rot-pt (list (- hw) (* 0.25 hh)) pt ang)
                     (hvac:rot-pt (list hw (* 0.25 hh)) pt ang) lay nil)
     (hvac:make-line (hvac:rot-pt (list (- hw) (* -0.25 hh)) pt ang)
                     (hvac:rot-pt (list hw (* -0.25 hh)) pt ang) lay nil)
    )
    (T
     ;; 双层/单层/防雨/自垂百叶风口: 外框 + 平行百叶条 + (双层加正交条)
     (hvac:make-rect-cen pt w h ang lay 0.0 xd)
     (hvac:make-line (hvac:rot-pt (list (- hw) (* 0.35 hh)) pt ang)
                     (hvac:rot-pt (list hw (* 0.35 hh)) pt ang) lay nil)
     (hvac:make-line (hvac:rot-pt (list (- hw) 0.0) pt ang)
                     (hvac:rot-pt (list hw 0.0) pt ang) lay nil)
     (hvac:make-line (hvac:rot-pt (list (- hw) (* -0.35 hh)) pt ang)
                     (hvac:rot-pt (list hw (* -0.35 hh)) pt ang) lay nil)
     (if (= dtype "DL")
       (progn
         (hvac:make-line (hvac:rot-pt (list (* -0.35 hw) (- hh)) pt ang)
                         (hvac:rot-pt (list (* -0.35 hw) hh) pt ang) lay nil)
         (hvac:make-line (hvac:rot-pt (list (* 0.35 hw) (- hh)) pt ang)
                         (hvac:rot-pt (list (* 0.35 hw) hh) pt ang) lay nil)
       )
     )
    )
  )
)

;; ----------------------------------------------------------------------------
;; 命令 13: FK - 常用风口绘制与连续布置
;; ----------------------------------------------------------------------------

(defun c:FK (/ dcl-id res types dtype w h q ang pt lbl-flag align-pk align-seg)
  (hvac:init-defaults)
  (setq types '("SQ" "DL" "SL" "SLOT" "RAIN" "GRAV" "SWIRL" "PYK" "JYK"))
  (setq dtype "SQ" w 400.0 h 400.0 q 500.0 lbl-flag T)
  (setq dcl-id (hvac:open-dialog "hvac_diffuser"))
  (if dcl-id
    (progn
      (hvac:populate-list "pop_dtype"
        '("方形散流器 (SQ)" "双层百叶风口 (DL)" "单层百叶风口 (SL)" "条形缝口 (SLOT)"
          "防雨百叶 (RAIN)" "自垂百叶 (GRAV)" "旋流风口 (SWIRL)"
          "板式排烟口 (PYK)" "加压送风口 (JYK)"))
      (set_tile "pop_dtype" "0")
      (set_tile "ed_dw" "400")
      (set_tile "ed_dh" "400")
      (set_tile "ed_dq" "500")
      (set_tile "chk_dlbl" "1")
      (action_tile "accept"
        (strcat
          "(setq dtype (nth (atoi (get_tile \"pop_dtype\")) types)"
          "      w (max 100.0 (atof (get_tile \"ed_dw\")))"
          "      h (max 100.0 (atof (get_tile \"ed_dh\")))"
          "      q (max 0.0 (atof (get_tile \"ed_dq\")))"
          "      lbl-flag (= (get_tile \"chk_dlbl\") \"1\"))"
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
      (if (null *hvac-diff-ang*) (setq *hvac-diff-ang* 0.0))
      (setq ang *hvac-diff-ang*)
      (setq pt T)
      (while pt
        (initget "Angle Align")
        (setq pt (getpoint (strcat "\n指定风口插入点 (当前转角 " (hvac:num-str (hvac:rad2deg ang) 0)
                                   "度) [旋转角(Angle)/对齐墙或风管(Align)/回车结束]: ")))
        (cond
          ((= pt "Angle")
           (setq ang (cond ((getreal (strcat "\n输入风口旋转角度(度) <" (hvac:num-str (hvac:rad2deg ang) 0) ">: ")))
                           ((hvac:rad2deg ang))))
           (setq ang (hvac:deg2rad ang) *hvac-diff-ang* ang)
          )
          ((= pt "Align")
           (setq align-pk (entsel "\n点选目标墙线或风管自动对齐方向: "))
           (if (and align-pk (setq align-seg (hvac:closest-seg-on-ent (car align-pk) (hvac:3d0 (cadr align-pk)))))
             (progn
               (setq ang (nth 1 align-seg) *hvac-diff-ang* ang)
               (princ (strcat "\n  -> 已对齐角度: " (hvac:num-str (hvac:rad2deg ang) 1) "度"))
             )
           )
          )
          ((listp pt)
           (hvac:draw-diffuser-geom (hvac:3d0 pt) dtype w h ang q)
           (if lbl-flag
             (progn
               (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
               (hvac:make-text
                 (polar (hvac:3d0 pt) (- ang (* 0.5 *hvac-pi*)) (+ (* 0.5 h) (* 0.9 (hvac:th))))
                 (strcat (itoa (fix w)) "x" (itoa (fix h)) " " (itoa (fix q)) "m3/h")
                 (* 0.8 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "C" nil
               )
             )
           )
          )
          (T (setq pt nil))
        )
      )
      (hvac:end-cmd)
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 14: FKJB - 房间风口智能矩形均布 (1/2 边距均布 + 自动均分风量)
;; ----------------------------------------------------------------------------

(defun c:FKJB (/ p1 p2 x0 y0 dx dy nx ny q-tot q-each w h ix iy px py cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq p1 (getpoint "\n指定房间对角点 1: "))
  (if p1 (setq p2 (getcorner p1 "\n指定房间对角点 2: ")))
  (if (and p1 p2)
    (progn
      (setq x0 (min (car p1) (car p2)) y0 (min (cadr p1) (cadr p2)))
      (setq dx (abs (- (car p2) (car p1))) dy (abs (- (cadr p2) (cadr p1))))
      ;; 按常规最大间距 4.0m 自动推荐默认行列数
      (setq nx (max 1 (hvac:ceil (/ dx 4000.0)))
            ny (max 1 (hvac:ceil (/ dy 4000.0))))
      (setq nx (cond ((getint (strcat "\nX方向列数 <" (itoa nx) ">: "))) (nx)))
      (setq ny (cond ((getint (strcat "\nY方向行数 <" (itoa ny) ">: "))) (ny)))
      (setq w (cond ((getreal "\n风口宽度(mm) <400>: ")) (400.0)))
      (setq h (cond ((getreal "\n风口高度(mm) <400>: ")) (400.0)))
      (setq q-tot (cond ((getreal "\n房间总送/排风量(m3/h) <2000>: ")) (2000.0)))
      (setq cnt (* (max 1 nx) (max 1 ny)))
      (setq q-each (/ q-tot (float cnt)))
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (setq ix 0)
      (while (< ix nx)
        (setq iy 0)
        (while (< iy ny)
          (setq px (+ x0 (* (/ dx (float nx)) (+ ix 0.5)))
                py (+ y0 (* (/ dy (float ny)) (+ iy 0.5))))
          (hvac:draw-diffuser-geom (list px py 0.0) "SQ" w h 0.0 q-each)
          (hvac:make-text (list px (- py (* 0.5 h) (* 0.85 (hvac:th))))
                          (strcat (itoa (fix w)) "x" (itoa (fix h)) " " (itoa (hvac:round q-each)))
                          (* 0.75 (hvac:th)) 0.0 "H-ANNO" "C" nil)
          (setq iy (1+ iy))
        )
        (setq ix (1+ ix))
      )
      (princ (strcat "\n[FKJB] 已按 " (itoa nx) "x" (itoa ny) " 均布 " (itoa cnt)
                     " 个风口，单口风量 " (itoa (hvac:round q-each)) " m3/h，间距 "
                     (hvac:num-str (/ dx (float nx) 1000.0) 2) "m x "
                     (hvac:num-str (/ dy (float ny) 1000.0) 2) "m。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 15: FVAL - 风管阀门与部件插入 (70℃/280℃防火阀/调节阀/止回阀/消声器/软接)
;; ----------------------------------------------------------------------------

(defun hvac:draw-duct-valve-geom (pt vtype w ang / lay hw hl xd tag)
  (setq lay (hvac:ensure-layer "H-VALVE" 1 "Continuous" 25))
  (setq hw (* 0.5 (float w)))
  (setq hl (cond
             ((= vtype "XSQ") 500.0)
             ((= vtype "RJ")  100.0)
             (T               105.0)
           ))
  (setq tag
    (cond
      ((= vtype "FD")  "FD70")
      ((= vtype "PFD") "PFD280")
      ((= vtype "PYF") "PYF280")
      ((= vtype "MD")  "MD")
      ((= vtype "VD")  "VD")
      ((= vtype "CD")  "CD")
      ((= vtype "XSQ") "消声器")
      ((= vtype "RJ")  "软接")
      (T vtype)
    )
  )
  (setq xd (list '("TYPE" . "DVALVE") (cons "SUB" vtype) (cons "NAME" tag) (cons "W" (itoa (fix w)))))
  (cond
    ((= vtype "RJ")
     ;; 软接头: 交叉锯齿线
     (hvac:make-rect-cen pt (* 2.0 hl) w ang lay 0.0 xd)
     (hvac:make-line (hvac:rot-pt (list (- hl) (- hw)) pt ang)
                     (hvac:rot-pt (list hl hw) pt ang) lay nil)
     (hvac:make-line (hvac:rot-pt (list (- hl) hw) pt ang)
                     (hvac:rot-pt (list hl (- hw)) pt ang) lay nil)
    )
    ((= vtype "XSQ")
     ;; 消声器: 矩形壳体 + 内部双折声学片
     (hvac:make-rect-cen pt (* 2.0 hl) (+ w 80.0) ang lay 0.0 xd)
     (hvac:make-line (hvac:rot-pt (list (- hl) (* 0.35 hw)) pt ang)
                     (hvac:rot-pt (list hl (* 0.35 hw)) pt ang) lay nil)
     (hvac:make-line (hvac:rot-pt (list (- hl) (* -0.35 hw)) pt ang)
                     (hvac:rot-pt (list hl (* -0.35 hw)) pt ang) lay nil)
    )
    (T
     ;; 标准风阀: 阀体双竖边 + 中间阀板斜线 + 防火阀加实心熔断标记 / 电动阀加圆圈M
     (hvac:make-rect-cen pt (* 2.0 hl) w ang lay 0.0 xd)
     (hvac:make-line (hvac:rot-pt (list (- hl) (- hw)) pt ang)
                     (hvac:rot-pt (list hl hw) pt ang) lay nil)
     (if (member vtype '("FD" "PFD" "PYF"))
       (progn
         ;; 防火阀标志: 中心实心黑点 + 外侧操作机构方框
         (hvac:make-circle pt (* 0.14 (min w 300.0)) lay nil)
         (hvac:make-line (hvac:rot-pt (list 0.0 hw) pt ang)
                         (hvac:rot-pt (list 0.0 (+ hw 180.0)) pt ang) lay nil)
         (hvac:make-rect-cen (hvac:rot-pt (list 0.0 (+ hw 250.0)) pt ang) 160.0 140.0 ang lay 0.0 nil)
       )
     )
     (if (= vtype "MD")
       (progn
         (hvac:make-line (hvac:rot-pt (list 0.0 hw) pt ang)
                         (hvac:rot-pt (list 0.0 (+ hw 160.0)) pt ang) lay nil)
         (hvac:make-circle (hvac:rot-pt (list 0.0 (+ hw 240.0)) pt ang) 80.0 lay nil)
       )
     )
    )
  )
  (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
  (hvac:make-text (hvac:rot-pt (list 0.0 (- (- hw) (* 1.1 (hvac:th)))) pt ang)
                  tag (* 0.8 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "C" nil)
)

(defun c:FVAL (/ vtype w pt ang pick ent xd seg-info keep)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "FD PFD PYF MD VD CD XSQ RJ")
  (setq vtype (getkword "\n选择风管阀件 [70防火阀(FD)/280排烟防火阀(PFD)/排烟阀(PYF)/电动阀(MD)/手动阀(VD)/止回阀(CD)/消声器(XSQ)/软接(RJ)] <FD>: "))
  (if (null vtype) (setq vtype "FD"))
  (setq w *hvac-duct-w* ang 0.0 keep T)
  (while keep
    (setq pick (entsel (strcat "\n点选目标风管中心线插入 " vtype " (自动投影并对齐该管段)，或回车手动选点/退出: ")))
    (if pick
      (progn
        (setq ent (car pick) pt (hvac:3d0 (cadr pick)))
        (setq xd (hvac:xdata-get ent))
        (if (and xd (= (hvac:alist-get "TYPE" xd "") "DUCT"))
          (setq w (atof (hvac:alist-get "W" xd (itoa (fix w)))))
        )
        (setq seg-info (hvac:closest-seg-on-ent ent pt))
        (if seg-info
          (setq pt (nth 0 seg-info) ang (nth 1 seg-info))
        )
        (hvac:draw-duct-valve-geom pt vtype w ang)
        (princ (strcat "\n[FVAL] 已精准投影对齐插入 " vtype " (W=" (itoa (fix w)) "mm)。"))
      )
      (progn
        (setq pt (getpoint "\n手动指定阀件中心 [直接回车结束 FVAL]: "))
        (if pt
          (progn
            (setq w (cond ((getreal (strcat "\n输入阀门宽度 W(mm) <" (itoa (fix w)) ">: "))) (w)))
            (setq ang (cond ((getangle pt "\n指定阀件方向角度 <0>: ")) (0.0)))
            (hvac:draw-duct-valve-geom (hvac:3d0 pt) vtype w ang)
            (princ (strcat "\n[FVAL] 已插入风管阀件 " vtype "。"))
          )
          (setq keep nil)
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 16: FP - 风机盘管 (FCU) 按负荷自动选型与布置 (含回风箱与送风口连管)
;; ----------------------------------------------------------------------------

(defun c:FP (/ kw fcu model q-air c-kw dn fw fd side pt ang lay hw hd stub-p diff-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq kw (cond ((getreal "\n输入单台盘管所需全冷量(kW, 自动匹配型号) <3.5>: ")) (3.5)))
  (setq fcu (hvac:select-fcu kw))
  (setq model (nth 0 fcu) q-air (nth 1 fcu) c-kw (nth 2 fcu)
        dn (nth 5 fcu) fw (float (nth 6 fcu)) fd (float (nth 7 fcu)))
  (princ (strcat "\n推荐选型: " model " (风量" (itoa q-air) "m3/h, 全冷量"
                 (hvac:num-str c-kw 1) "kW, 接管DN" (itoa dn) ", 外形"
                 (itoa (fix fw)) "x" (itoa (fix fd)) "mm)"))
  (initget "Left Right")
  (setq side (getkword "\n接管方向 [左接管(Left)/右接管(Right)] <Left>: "))
  (if (null side) (setq side "Left"))
  (setq lay (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35))
  (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
  (while (setq pt (getpoint "\n指定风机盘管插入中心 [回车结束]: "))
    (setq ang (cond ((getangle pt "\n指定送风朝向角度 <0>: ")) (0.0)))
    (setq pt (hvac:3d0 pt))
    (setq hw (* 0.5 fw) hd (* 0.5 fd))
    ;; 主机轮廓 (X沿送风方向深fd, Y垂直方向宽fw)
    (hvac:make-rect-cen pt fd fw ang lay 0.0
      (list '("TYPE" . "EQUIP") '("SUB" . "FCU") (cons "NAME" model)
            (cons "SPEC" (strcat "Q=" (itoa q-air) "m3/h Qc=" (hvac:num-str c-kw 1) "kW"))
            (cons "Q" (itoa q-air))))
    ;; 表冷器斜线示意
    (hvac:make-line (hvac:rot-pt (list 0.0 (- hw)) pt ang)
                    (hvac:rot-pt (list 0.0 hw) pt ang) lay nil)
    ;; 接管侧水管连接点标记 (供/回/冷凝三点)
    (setq stub-p (if (= side "Left") (+ hw 80.0) (- (- hw) 80.0)))
    (hvac:make-circle (hvac:rot-pt (list -80.0 stub-p) pt ang) 25.0 (hvac:pipe-layer "LDG") nil)
    (hvac:make-circle (hvac:rot-pt (list   0.0 stub-p) pt ang) 25.0 (hvac:pipe-layer "LDH") nil)
    (hvac:make-circle (hvac:rot-pt (list  80.0 stub-p) pt ang) 25.0 (hvac:pipe-layer "LN")  nil)
    ;; 送风短管 + 双层百叶送风口
    (hvac:draw-duct-seg-walls (hvac:rot-pt (list hd 0.0) pt ang)
                              (hvac:rot-pt (list (+ hd 350.0) 0.0) pt ang)
                              (* 0.35 fw) (hvac:duct-layer "SF") 0.0 nil nil)
    (setq diff-p (hvac:rot-pt (list (+ hd 450.0) 0.0) pt ang))
    (hvac:draw-diffuser-geom diff-p "DL" 200.0 (* 0.7 fw) ang q-air)
    ;; 设备标注
    (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
    (hvac:make-text pt model (* 0.75 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "MC" nil)
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 17: FJ - 暖通主要设备图库插入 (AHU/PAU/离心风机/轴流风机/水泵/冷机/冷却塔/分集水器)
;; ----------------------------------------------------------------------------

(defun c:FJ (/ etype pt ang lay l w spec tag)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "AHU PAU CFAN AFAN PUMP CHILLER TOWER MANIFOLD")
  (setq etype (getkword "\n选择设备 [空调机组(AHU)/新风机组(PAU)/离心风机(CFAN)/轴流风机(AFAN)/水泵(PUMP)/冷机(CHILLER)/冷却塔(TOWER)/分集水器(MANIFOLD)] <AHU>: "))
  (if (null etype) (setq etype "AHU"))
  (setq lay (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35))
  (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
  (setq pt (getpoint "\n指定设备中心插入点: "))
  (if pt
    (progn
      (setq ang (cond ((getangle pt "\n指定设备朝向角度 <0>: ")) (0.0)))
      (setq pt (hvac:3d0 pt))
      (cond
        ((or (= etype "AHU") (= etype "PAU"))
         (setq l (if (= etype "AHU") 3600.0 1800.0) w (if (= etype "AHU") 1600.0 1000.0))
         (setq tag (if (= etype "AHU") "组合式空调机组 AHU" "吊顶新风机组 PAU"))
         (hvac:make-rect-cen pt l w ang lay 0.0
           (list '("TYPE" . "EQUIP") (cons "SUB" etype) (cons "NAME" tag)
                 (cons "SPEC" (strcat (itoa (fix l)) "x" (itoa (fix w))))))
         ;; 分段分隔线(过滤段/表冷段/风机段)
         (hvac:make-line (hvac:rot-pt (list (* -0.2 l) (* -0.5 w)) pt ang)
                         (hvac:rot-pt (list (* -0.2 l) (* 0.5 w)) pt ang) lay nil)
         (hvac:make-line (hvac:rot-pt (list (* 0.2 l) (* -0.5 w)) pt ang)
                         (hvac:rot-pt (list (* 0.2 l) (* 0.5 w)) pt ang) lay nil)
         (hvac:make-circle (hvac:rot-pt (list (* 0.35 l) 0.0) pt ang) (* 0.3 w) lay nil)
         (hvac:make-text pt etype (hvac:th) (hvac:readable-ang ang) "H-ANNO" "MC" nil)
        )
        ((= etype "CFAN")
         ;; 离心风机蜗壳符号
         (hvac:make-circle pt 450.0 lay
           (list '("TYPE" . "EQUIP") '("SUB" . "CFAN") '("NAME" . "离心风机") '("SPEC" . "D900")))
         (hvac:make-line (hvac:rot-pt '(0.0 450.0) pt ang) (hvac:rot-pt '(650.0 450.0) pt ang) lay nil)
         (hvac:make-line (hvac:rot-pt '(450.0 0.0) pt ang) (hvac:rot-pt '(650.0 0.0) pt ang) lay nil)
         (hvac:make-line (hvac:rot-pt '(650.0 0.0) pt ang) (hvac:rot-pt '(650.0 450.0) pt ang) lay nil)
         (hvac:make-text pt "离心风机" (* 0.75 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "MC" nil)
        )
        ((= etype "AFAN")
         ;; 轴流/混流风机符号
         (hvac:make-rect-cen pt 900.0 600.0 ang lay 0.0
           (list '("TYPE" . "EQUIP") '("SUB" . "AFAN") '("NAME" . "轴流风机") '("SPEC" . "900x600")))
         (hvac:make-line (hvac:rot-pt '(-450.0 -300.0) pt ang) (hvac:rot-pt '(450.0 0.0) pt ang) lay nil)
         (hvac:make-line (hvac:rot-pt '(-450.0  300.0) pt ang) (hvac:rot-pt '(450.0 0.0) pt ang) lay nil)
         (hvac:make-text (hvac:rot-pt '(0.0 -450.0) pt ang) "轴流风机" (* 0.75 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "C" nil)
        )
        ((= etype "PUMP")
         ;; 循环水泵国标符号 (圆 + 内接指向箭头三角形)
         (hvac:make-circle pt 300.0 lay
           (list '("TYPE" . "EQUIP") '("SUB" . "PUMP") '("NAME" . "空调循环水泵") '("SPEC" . "PUMP")))
         (hvac:make-lwpoly
           (list (hvac:rot-pt '(-180.0 -220.0) pt ang)
                 (hvac:rot-pt '(300.0 0.0) pt ang)
                 (hvac:rot-pt '(-180.0 220.0) pt ang))
           T lay 0.0 nil)
         (hvac:make-text (hvac:rot-pt '(0.0 -450.0) pt ang) "水泵" (* 0.75 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "C" nil)
        )
        ((= etype "CHILLER")
         ;; 冷水机组
         (hvac:make-rect-cen pt 4200.0 1800.0 ang lay 0.0
           (list '("TYPE" . "EQUIP") '("SUB" . "CHILLER") '("NAME" . "冷水机组") '("SPEC" . "4200x1800")))
         (hvac:make-rect-cen (hvac:rot-pt '(0.0 420.0) pt ang) 3600.0 560.0 ang lay 0.0 nil)
         (hvac:make-rect-cen (hvac:rot-pt '(0.0 -420.0) pt ang) 3600.0 560.0 ang lay 0.0 nil)
         (hvac:make-text pt "冷水机组 CH" (hvac:th) (hvac:readable-ang ang) "H-ANNO" "MC" nil)
        )
        ((= etype "TOWER")
         ;; 冷却塔
         (hvac:make-rect-cen pt 3200.0 3200.0 ang lay 0.0
           (list '("TYPE" . "EQUIP") '("SUB" . "TOWER") '("NAME" . "冷却塔") '("SPEC" . "3200x3200")))
         (hvac:make-circle pt 1200.0 lay nil)
         (hvac:make-text pt "冷却塔 CT" (hvac:th) (hvac:readable-ang ang) "H-ANNO" "MC" nil)
        )
        ((= etype "MANIFOLD")
         ;; 分集水器
         (hvac:make-rect-cen pt 2400.0 450.0 ang lay 0.0
           (list '("TYPE" . "EQUIP") '("SUB" . "MANIFOLD") '("NAME" . "分集水器") '("SPEC" . "DN350 L=2400")))
         (hvac:make-text pt "分/集水器" (* 0.8 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "MC" nil)
        )
      )
      (princ (strcat "\n[FJ] 设备 " etype " 已布置完成。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 18: SBJC - 快速绘制设备混凝土基础 (块状/条形基础，对标董师傅设计助手)
;; ----------------------------------------------------------------------------

(defun c:SBJC (/ mode p1 p2 pad x1 y1 x2 y2 w h lay ins-lay strip-w)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Block Strip")
  (setq mode (getkword "\n基础类型 [块状基础(Block)/条形基础(Strip)] <Block>: "))
  (if (null mode) (setq mode "Block"))
  (setq pad (cond ((getreal "\n基础单边外扩尺寸(mm, 常规100~150) <150>: ")) (150.0)))
  (setq p1 (getpoint "\n指定设备轮廓对角点 1: "))
  (if p1 (setq p2 (getcorner p1 "\n指定设备轮廓对角点 2: ")))
  (if (and p1 p2)
    (progn
      (setq x1 (- (min (car p1) (car p2)) pad)
            y1 (- (min (cadr p1) (cadr p2)) pad)
            x2 (+ (max (car p1) (car p2)) pad)
            y2 (+ (max (cadr p1) (cadr p2)) pad))
      (setq w (- x2 x1) h (- y2 y1))
      (setq lay (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35))
      (setq ins-lay (hvac:ensure-layer "H-DUCT-INS" 8 "DASHED" 15))
      (if (= mode "Block")
        (progn
          (hvac:make-rect (list x1 y1) (list x2 y2) lay 0.0
            (list '("TYPE" . "FOUNDATION") '("SUB" . "BLOCK")
                  (cons "SPEC" (strcat (itoa (fix w)) "x" (itoa (fix h))))))
          ;; 四角斜向剖面线示意混凝土台座
          (hvac:make-line (list x1 (+ y1 180.0)) (list (+ x1 180.0) y1) ins-lay nil)
          (hvac:make-line (list (- x2 180.0) y1) (list x2 (+ y1 180.0)) ins-lay nil)
          (hvac:make-line (list x1 (- y2 180.0)) (list (+ x1 180.0) y2) ins-lay nil)
          (hvac:make-line (list (- x2 180.0) y2) (list x2 (- y2 180.0)) ins-lay nil)
        )
        (progn
          ;; 双条形基础 (上下两侧各一条宽300mm混凝土条)
          (setq strip-w (min 300.0 (* 0.25 h)))
          (hvac:make-rect (list x1 y1) (list x2 (+ y1 strip-w)) lay 0.0 nil)
          (hvac:make-rect (list x1 (- y2 strip-w)) (list x2 y2) lay 0.0 nil)
        )
      )
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (hvac:make-text (list (* 0.5 (+ x1 x2)) (- y1 (* 1.1 (hvac:th))))
                      (strcat "设备基础 " (itoa (fix w)) "x" (itoa (fix h)) "xH200")
                      (* 0.8 (hvac:th)) 0.0 "H-ANNO" "C" nil)
      (princ "\n[SBJC] 设备基础绘制完成。")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 19: PYAN - 快速绘制排烟阀/加压风口手动执行机构按钮 (对标董师傅助手)
;; ----------------------------------------------------------------------------

(defun c:PYAN (/ p1 p2 lay ins-lay r)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq lay (hvac:ensure-layer "H-VALVE" 1 "Continuous" 25))
  (setq ins-lay (hvac:ensure-layer "H-OPEN" 6 "DASHED" 20))
  (setq r (* 1.6 (float *hvac-scale*)))
  (while (setq p1 (getpoint "\n点选排烟阀/送风口位置 [回车结束]: "))
    (setq p2 (getpoint p1 "\n点选距地1.3~1.5m手动开启按钮墙面安装位置: "))
    (if p2
      (progn
        (setq p1 (hvac:3d0 p1) p2 (hvac:3d0 p2))
        ;; 钢丝绳/电动控制虚线
        (hvac:make-line p1 p2 ins-lay nil)
        ;; 手动执行机构方框+中心圆按钮符号
        (hvac:make-rect-cen p2 (* 2.4 r) (* 2.4 r) 0.0 lay 0.0
          (list '("TYPE" . "DVALVE") '("SUB" . "PYAN") '("NAME" . "手动开启装置")))
        (hvac:make-circle p2 (* 0.7 r) lay nil)
        (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
        (hvac:make-text (list (+ (car p2) (* 1.8 r)) (cadr p2))
                        "手动开启装置(H+1.4m)" (* 0.75 (hvac:th)) 0.0 "H-ANNO" "ML" nil)
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 20: FKLG - 风口与多段主风管智能垂直连支管 (自动承继主风管系统与标高)
;; ----------------------------------------------------------------------------

(defun c:FKLG (/ pick-main ent-m xd sys el seg-info foot-pt pt-fk br-w)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq pick-main (entsel "\n请点选主风管中心线 (支持多段弯折主风管): "))
  (if pick-main
    (progn
      (setq ent-m (car pick-main))
      (setq xd (hvac:xdata-get ent-m))
      (setq sys (if xd (hvac:alist-get "SYS" xd *hvac-duct-sys*) *hvac-duct-sys*))
      (setq el  (if xd (atof (hvac:alist-get "EL" xd (hvac:num-str *hvac-duct-el* 2))) *hvac-duct-el*))
      (if (hvac:ent-segments ent-m)
        (progn
          (setq br-w (cond ((getreal "\n输入支管宽度 W(mm) <250>: ")) (250.0)))
          (while (setq pt-fk (getpoint "\n点选风口中心 [回车结束]: "))
            (setq pt-fk (hvac:3d0 pt-fk))
            (setq seg-info (hvac:closest-seg-on-ent ent-m pt-fk))
            (if seg-info
              (progn
                (setq foot-pt (nth 0 seg-info))
                (if (> (distance pt-fk foot-pt) 50.0)
                  (hvac:draw-duct-run (list foot-pt pt-fk)
                                      sys "RECT" br-w br-w el 500.0 0.0 T nil)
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

(princ)
