;;; ============================================================================
;;; HVACPro - 05_pipe.lsp
;;; 空调水、采暖、地暖盘管与多联机管路系统模块 (8个核心命令)
;;; 命令: SG, SGLG, SVAL, SRQ, DNPG, VRV, SGZD, SGTG
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 核心辅助: 平行偏移多段线 (用于双管/三管并行绘制与拐角等距倒角连接)
;; ----------------------------------------------------------------------------

(defun hvac:offset-polyline (pts dist / n i res p0 p1 p2 a1 a2 l1a l1b l2a l2b ip)
  (if (or (< (length pts) 2) (< (abs dist) 1e-6))
    pts
    (progn
      (setq n (length pts) res nil)
      ;; 起点偏移
      (setq a1 (angle (nth 0 pts) (nth 1 pts)))
      (setq res (list (polar (nth 0 pts) (+ a1 (* 0.5 *hvac-pi*)) dist)))
      ;; 中间拐点求交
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
      ;; 终点偏移
      (setq a2 (angle (nth (- n 2) pts) (nth (1- n) pts)))
      (setq res (append res (list (polar (nth (1- n) pts) (+ a2 (* 0.5 *hvac-pi*)) dist))))
      res
    )
  )
)

(defun hvac:pipe-xdata (sys dn el slope)
  (list
    '("TYPE" . "PIPE")
    (cons "SYS" (strcase sys))
    (cons "DN"  (itoa (fix dn)))
    (cons "EL"  (hvac:num-str el 2))
    (cons "SLOPE" (hvac:num-str slope 4))
  )
)

;; ----------------------------------------------------------------------------
;; 命令 21: SG - 智能绘制空调水 / 采暖 / 冷凝水管 (支持单管/双管/三管并行)
;; ----------------------------------------------------------------------------

(defun c:SG (/ dcl-id res sys-modes mode-idx sys-list dn-list pts p1 pt off-pts
               sys1 sys2 sys3 lay1 lay2 lay3 pw)
  (hvac:init-defaults)
  (setq sys-modes '("LD2" "LD3" "LQ2" "CN2" "LDG" "LDH" "LN"))
  (setq dcl-id (hvac:open-dialog "hvac_pipe_draw"))
  (if dcl-id
    (progn
      (hvac:populate-list "pop_psys"
        '("空调冷冻供回双管 (LDG+LDH)"
          "空调冷冻+冷凝三管 (LDG+LDH+LN)"
          "空调冷却供回双管 (LQG+LQH)"
          "采暖供回双管 (CNG+CNH)"
          "单管 - 冷冻供水 (LDG)"
          "单管 - 冷冻回水 (LDH)"
          "单管 - 空调冷凝水 (LN)"))
      (set_tile "pop_psys" "0")
      (set_tile "ed_pdn" (itoa *hvac-pipe-dn*))
      (set_tile "ed_pel" (hvac:num-str *hvac-pipe-el* 2))
      (set_tile "ed_pgap" (itoa (fix *hvac-pipe-gap*)))
      (action_tile "accept"
        (strcat
          "(setq mode-idx (atoi (get_tile \"pop_psys\"))"
          "      *hvac-pipe-dn* (max 15 (atoi (get_tile \"ed_pdn\")))"
          "      *hvac-pipe-el* (atof (get_tile \"ed_pel\"))"
          "      *hvac-pipe-gap* (max 50.0 (atof (get_tile \"ed_pgap\"))))"
          "(done_dialog 1)"
        )
      )
      (action_tile "cancel" "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
    )
    (setq res 1 mode-idx 0)
  )
  (if (= res 1)
    (progn
      (hvac:begin-cmd)
      (setq p1 (getpoint "\n指定水管起点: "))
      (if p1
        (progn
          (setq pts (list (hvac:3d0 p1)))
          (while (setq pt (getpoint (last pts) "\n指定下一点 [回车结束]: "))
            (setq pts (append pts (list (hvac:3d0 pt))))
            (grdraw (nth (- (length pts) 2) pts) (last pts) 4 1)
          )
          (redraw)
          (if (>= (length pts) 2)
            (progn
              (setq pw (* 0.45 (float *hvac-scale*)))
              (cond
                ((= mode-idx 0) ;; 冷冻双管
                 (hvac:make-lwpoly (hvac:offset-polyline pts (* 0.5 *hvac-pipe-gap*)) nil
                   (hvac:pipe-layer "LDG") pw (hvac:pipe-xdata "LDG" *hvac-pipe-dn* *hvac-pipe-el* 0.002))
                 (hvac:make-lwpoly (hvac:offset-polyline pts (* -0.5 *hvac-pipe-gap*)) nil
                   (hvac:pipe-layer "LDH") pw (hvac:pipe-xdata "LDH" *hvac-pipe-dn* *hvac-pipe-el* 0.002))
                )
                ((= mode-idx 1) ;; 冷冻+冷凝三管
                 (hvac:make-lwpoly (hvac:offset-polyline pts *hvac-pipe-gap*) nil
                   (hvac:pipe-layer "LDG") pw (hvac:pipe-xdata "LDG" *hvac-pipe-dn* *hvac-pipe-el* 0.002))
                 (hvac:make-lwpoly pts nil
                   (hvac:pipe-layer "LDH") pw (hvac:pipe-xdata "LDH" *hvac-pipe-dn* *hvac-pipe-el* 0.002))
                 (hvac:make-lwpoly (hvac:offset-polyline pts (- *hvac-pipe-gap*)) nil
                   (hvac:pipe-layer "LN") (* 0.7 pw) (hvac:pipe-xdata "LN" 25 (- *hvac-pipe-el* 0.15) 0.01))
                )
                ((= mode-idx 2) ;; 冷却双管
                 (hvac:make-lwpoly (hvac:offset-polyline pts (* 0.5 *hvac-pipe-gap*)) nil
                   (hvac:pipe-layer "LQG") pw (hvac:pipe-xdata "LQG" *hvac-pipe-dn* *hvac-pipe-el* 0.002))
                 (hvac:make-lwpoly (hvac:offset-polyline pts (* -0.5 *hvac-pipe-gap*)) nil
                   (hvac:pipe-layer "LQH") pw (hvac:pipe-xdata "LQH" *hvac-pipe-dn* *hvac-pipe-el* 0.002))
                )
                ((= mode-idx 3) ;; 采暖双管
                 (hvac:make-lwpoly (hvac:offset-polyline pts (* 0.5 *hvac-pipe-gap*)) nil
                   (hvac:pipe-layer "CNG") pw (hvac:pipe-xdata "CNG" *hvac-pipe-dn* *hvac-pipe-el* 0.003))
                 (hvac:make-lwpoly (hvac:offset-polyline pts (* -0.5 *hvac-pipe-gap*)) nil
                   (hvac:pipe-layer "CNH") pw (hvac:pipe-xdata "CNH" *hvac-pipe-dn* *hvac-pipe-el* 0.003))
                )
                (T ;; 单管
                 (setq sys1 (nth mode-idx sys-modes))
                 (hvac:make-lwpoly pts nil
                   (hvac:pipe-layer sys1) pw (hvac:pipe-xdata sys1 *hvac-pipe-dn* *hvac-pipe-el*
                                                             (if (= sys1 "LN") 0.01 0.002)))
                )
              )
              (princ (strcat "\n[SG] 水管绘制完成 (DN" (itoa *hvac-pipe-dn*)
                             ", 单管长 " (hvac:num-str (/ (hvac:poly-length pts nil) 1000.0) 2) "m)。"))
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
;; 命令 22: SGLG - 布置水管立管并自动递增编号 (单立管/双立管)
;; ----------------------------------------------------------------------------

(defun c:SGLG (/ mode prefix dn pt r p-tag lay1 lay2)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Single Dual")
  (setq mode (getkword "\n立管组数 [单立管(Single)/供回双立管(Dual)] <Dual>: "))
  (if (null mode) (setq mode "Dual"))
  (setq prefix (getstring "\n立管编号前缀(如 KL/NL/LN) <KL>: "))
  (if (= prefix "") (setq prefix "KL"))
  (setq dn (cond ((getint (strcat "\n立管管径 DN <" (itoa *hvac-pipe-dn*) ">: "))) (*hvac-pipe-dn*)))
  (setq r (* 0.85 (float *hvac-scale*)))
  (setq lay1 (hvac:pipe-layer "LDG") lay2 (hvac:pipe-layer "LDH"))
  (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
  (while (setq pt (getpoint (strcat "\n指定立管 " prefix "-" (itoa *hvac-riser-num*) " 位置 [回车结束]: ")))
    (setq pt (hvac:3d0 pt))
    (if (= mode "Dual")
      (progn
        (hvac:make-circle (list (- (car pt) (* 1.8 r)) (cadr pt) 0.0) r lay1
          (list '("TYPE" . "PIPE_RISER") '("SYS" . "LDG") (cons "DN" (itoa dn))
                (cons "TAG" (strcat prefix "-" (itoa *hvac-riser-num*)))))
        (hvac:make-circle (list (+ (car pt) (* 1.8 r)) (cadr pt) 0.0) r lay2
          (list '("TYPE" . "PIPE_RISER") '("SYS" . "LDH") (cons "DN" (itoa dn))
                (cons "TAG" (strcat prefix "-" (itoa *hvac-riser-num*)))))
      )
      (hvac:make-circle pt r lay1
        (list '("TYPE" . "PIPE_RISER") '("SYS" . "LDG") (cons "DN" (itoa dn))
              (cons "TAG" (strcat prefix "-" (itoa *hvac-riser-num*)))))
    )
    ;; 引线与编号
    (setq p-tag (list (+ (car pt) (* 5.0 r)) (+ (cadr pt) (* 4.0 r)) 0.0))
    (hvac:make-lwpoly (list pt p-tag (list (+ (car p-tag) (* 8.0 r)) (cadr p-tag) 0.0)) nil "H-ANNO" 0.0 nil)
    (hvac:make-text (list (+ (car p-tag) (* 0.5 r)) (+ (cadr p-tag) (* 0.35 (hvac:th))))
                    (strcat prefix "-" (itoa *hvac-riser-num*) " DN" (itoa dn))
                    (* 0.85 (hvac:th)) 0.0 "H-ANNO" "L" nil)
    (setq *hvac-riser-num* (1+ *hvac-riser-num*))
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 23: SVAL - 水管阀门与附件插入 (自动对齐管线旋转)
;; ----------------------------------------------------------------------------

(defun hvac:draw-water-valve-geom (pt vtype dn ang / lay s xd)
  (setq lay (hvac:ensure-layer "H-VALVE" 1 "Continuous" 25))
  (setq s (* 2.0 (float *hvac-scale*)))
  (setq xd (list '("TYPE" . "WVALVE") (cons "SUB" vtype) (cons "DN" (itoa dn))))
  (cond
    ((member vtype '("GATE" "GLOBE" "BUTTER" "BAL" "E2V"))
     ;; 标准蝶形/双三角水阀符号
     (hvac:make-lwpoly
       (list (hvac:rot-pt (list (- s) (- (* 0.6 s))) pt ang)
             (hvac:rot-pt (list (- s) (* 0.6 s)) pt ang)
             (hvac:rot-pt (list s (- (* 0.6 s))) pt ang)
             (hvac:rot-pt (list s (* 0.6 s)) pt ang))
       T lay 0.0 xd)
     (cond
       ((= vtype "GLOBE")
        (hvac:make-circle pt (* 0.22 s) lay nil))
       ((= vtype "BUTTER")
        (hvac:make-line (hvac:rot-pt (list 0.0 (- (* 0.7 s))) pt ang)
                        (hvac:rot-pt (list 0.0 (* 0.7 s)) pt ang) lay nil))
       ((= vtype "E2V")
        (hvac:make-line pt (hvac:rot-pt (list 0.0 (* 1.1 s)) pt ang) lay nil)
        (hvac:make-circle (hvac:rot-pt (list 0.0 (* 1.55 s)) pt ang) (* 0.45 s) lay nil))
       ((= vtype "BAL")
        (hvac:make-line pt (hvac:rot-pt (list 0.0 (* 1.1 s)) pt ang) lay nil)
        (hvac:make-rect-cen (hvac:rot-pt (list 0.0 (* 1.4 s)) pt ang) (* 0.8 s) (* 0.6 s) ang lay 0.0 nil))
     )
    )
    ((= vtype "CHECK")
     ;; 止回阀: 框+箭头斜线+止回实心端
     (hvac:make-lwpoly
       (list (hvac:rot-pt (list (- s) (- (* 0.55 s))) pt ang)
             (hvac:rot-pt (list (- s) (* 0.55 s)) pt ang)
             (hvac:rot-pt (list s (- (* 0.55 s))) pt ang)
             (hvac:rot-pt (list s (* 0.55 s)) pt ang))
       T lay 0.0 xd)
     (hvac:make-solid
       (hvac:rot-pt (list (- s) (- (* 0.55 s))) pt ang)
       (hvac:rot-pt (list (- s) (* 0.55 s)) pt ang)
       pt nil lay nil)
    )
    ((= vtype "YFILT")
     ;; Y型过滤器
     (hvac:make-line (hvac:rot-pt (list (- s) 0.0) pt ang)
                     (hvac:rot-pt (list s 0.0) pt ang) lay xd)
     (hvac:make-line pt (hvac:rot-pt (list (* 0.8 s) (- (* 1.0 s))) pt ang) lay nil)
     (hvac:make-line (hvac:rot-pt (list (* 0.55 s) (- (* 1.2 s))) pt ang)
                     (hvac:rot-pt (list (* 1.05 s) (- (* 0.8 s))) pt ang) lay nil)
    )
    ((= vtype "AIRV")
     ;; 自动排气阀
     (hvac:make-line pt (hvac:rot-pt (list 0.0 (* 1.2 s)) pt ang) lay xd)
     (hvac:make-circle (hvac:rot-pt (list 0.0 (* 1.65 s)) pt ang) (* 0.45 s) lay nil)
    )
    (T ;; 软接头
     (hvac:make-rect-cen pt (* 1.6 s) (* 0.8 s) ang lay 0.0 xd)
     (hvac:make-line (hvac:rot-pt (list (* -0.8 s) (* -0.4 s)) pt ang)
                     (hvac:rot-pt (list (* 0.8 s) (* 0.4 s)) pt ang) lay nil)
    )
  )
)

(defun c:SVAL (/ vtype pick ent pt ang dn xd seg-info keep)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "GATE GLOBE BUTTER CHECK YFILT E2V BAL AIRV FLEX")
  (setq vtype (getkword "\n选择水阀 [闸阀(GATE)/截止阀(GLOBE)/蝶阀(BUTTER)/止回阀(CHECK)/Y过滤器(YFILT)/电动二通阀(E2V)/平衡阀(BAL)/排气阀(AIRV)/软接(FLEX)] <GLOBE>: "))
  (if (null vtype) (setq vtype "GLOBE"))
  (setq dn *hvac-pipe-dn* ang 0.0 keep T)
  (while keep
    (setq pick (entsel (strcat "\n点选水管位置插入 " vtype " (自动投影并对齐该管段)，或回车手动选点/退出: ")))
    (if pick
      (progn
        (setq ent (car pick) pt (hvac:3d0 (cadr pick)))
        (setq xd (hvac:xdata-get ent))
        (if (and xd (= (hvac:alist-get "TYPE" xd "") "PIPE"))
          (setq dn (atoi (hvac:alist-get "DN" xd (itoa dn))))
        )
        (setq seg-info (hvac:closest-seg-on-ent ent pt))
        (if seg-info
          (setq pt (nth 0 seg-info) ang (nth 1 seg-info))
        )
        (hvac:draw-water-valve-geom pt vtype dn ang)
        (princ (strcat "\n[SVAL] 已精准投影对齐插入 " vtype " (DN" (itoa dn) ")。"))
      )
      (progn
        (setq pt (getpoint "\n手动指定水阀插入点 [直接回车结束 SVAL]: "))
        (if pt
          (progn
            (setq ang (cond ((getangle pt "\n指定水阀方向 <0>: ")) (0.0)))
            (hvac:draw-water-valve-geom (hvac:3d0 pt) vtype dn ang)
            (princ (strcat "\n[SVAL] 已插入水阀 " vtype "。"))
          )
          (setq keep nil)
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 24: SRQ - 散热器按热负荷自动选片并沿窗居中布置
;; ----------------------------------------------------------------------------

(defun c:SRQ (/ q-w q-per model slices len dep p1 p2 cen ang lay i x)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq q-w (cond ((getreal "\n输入房间/本组散热器设计热负荷(W) <1500>: ")) (1500.0)))
  (setq q-per (cond ((getreal "\n输入单片散热量(W/片, 钢柱600常用115~135) <120>: ")) (120.0)))
  (setq model (getstring "\n散热器型号代号 <GZ600>: "))
  (if (= model "") (setq model "GZ600"))
  ;; 考虑 1.1 修正系数向上取偶数片
  (setq slices (hvac:ceil (/ (* 1.1 q-w) (max 20.0 q-per))))
  (if (= (rem slices 2) 1) (setq slices (1+ slices)))
  (setq len (* slices 60.0) dep 140.0)
  (princ (strcat "\n计算结果: 选用 " model "-" (itoa slices) "片 (实际散热量 "
                 (itoa (fix (* slices q-per))) "W, 长" (itoa (fix len)) "mm)"))
  (setq p1 (getpoint "\n点选窗台左端/墙面方向点1: "))
  (if p1 (setq p2 (getpoint p1 "\n点选窗台右端/墙面方向点2: ")))
  (if (and p1 p2)
    (progn
      (setq cen (hvac:midpt p1 p2) ang (angle p1 p2))
      (setq lay (hvac:ensure-layer "H-RAD" 1 "Continuous" 30))
      ;; 散热器外框 (距墙居中偏移 120mm)
      (setq cen (polar cen (- ang (* 0.5 *hvac-pi*)) 120.0))
      (hvac:make-rect-cen cen len dep ang lay 0.0
        (list '("TYPE" . "EQUIP") '("SUB" . "RAD") (cons "NAME" model)
              (cons "SPEC" (strcat model "-" (itoa slices) "片"))
              (cons "QTY" (itoa slices))))
      ;; 内部片状肋片竖线
      (setq i 1)
      (while (< i slices)
        (setq x (+ (* -0.5 len) (* i 60.0)))
        (hvac:make-line (hvac:rot-pt (list x (* -0.5 dep)) cen ang)
                        (hvac:rot-pt (list x (* 0.5 dep)) cen ang) lay nil)
        (setq i (1+ i))
      )
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (hvac:make-text (polar cen (- ang (* 0.5 *hvac-pi*)) (+ (* 0.5 dep) (* 0.9 (hvac:th))))
                      (strcat model "-" (itoa slices) "片")
                      (* 0.8 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "C" nil)
      (princ "\n[SRQ] 散热器布置完成。")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 25: DNPG - 地暖盘管自动绘制 (规范回字形/蛇形 + 实时管长与面积统计 + >120m预警)
;; ----------------------------------------------------------------------------

(defun hvac:gen-spiral-coil (x0 y0 x1 y1 sp / k sx0 sy0 sx1 sy1 rx0 ry0 rx1 ry1 exit-x
                                              in-pts out-rings ring pts clean p prev)
  ;; 生成建筑暖通最规范的「双回折回字形」地暖盘管坐标序列:
  ;; 数学证明: 100% 水平/竖直正交、零斜跨、零自交，供回水严格交替排布温度最均匀!
  (setq sp (float sp) x0 (float x0) y0 (float y0) x1 (float x1) y1 (float y1))
  (setq in-pts nil out-rings nil k 0)
  (while (and (>= (- (- x1 x0) (* 4.0 k sp)) (- (* 4.0 sp) 1e-4))
              (>= (- (- y1 y0) (* 4.0 k sp)) (- (* 4.0 sp) 1e-4)))
    (setq sx0 (+ x0 (* 2.0 k sp))
          sy0 (+ y0 (* 2.0 k sp))
          sx1 (- x1 (* 2.0 k sp))
          sy1 (- y1 (* 2.0 k sp)))
    (if (= k 0) (setq in-pts (list (list sx0 sy0))))
    (setq in-pts (append in-pts
                   (list (list sx1 sy0) (list sx1 sy1)
                         (list sx0 sy1) (list sx0 (+ sy0 (* 2.0 sp))))))
    (setq rx0 (+ x0 (* (+ (* 2.0 k) 1.0) sp))
          ry0 (+ y0 (* (+ (* 2.0 k) 1.0) sp))
          rx1 (- x1 (* (+ (* 2.0 k) 1.0) sp))
          ry1 (- y1 (* (+ (* 2.0 k) 1.0) sp)))
    (setq exit-x (if (= k 0) x0 (+ x0 (* (- (* 2.0 k) 1.0) sp))))
    (setq ring (list (list rx0 (+ ry0 (* 2.0 sp)))
                     (list rx0 ry1)
                     (list rx1 ry1)
                     (list rx1 ry0)
                     (list exit-x ry0)))
    (setq out-rings (cons ring out-rings))
    (setq k (1+ k))
  )
  (if (= k 0)
    (hvac:gen-snake-coil x0 y0 x1 y1 sp)
    (progn
      (setq sx0 (+ x0 (* 2.0 k sp))
            sy0 (+ y0 (* 2.0 k sp))
            sx1 (- x1 (* 2.0 k sp))
            sy1 (- y1 (* 2.0 k sp)))
      ;; 中心核心区无缝正交折返至最内圈回水起点 (sx0 - sp, sy0 + sp)
      (cond
        ((and (>= (- sy1 sy0) (- (* 2.0 sp) 1e-4)) (>= (- sx1 sx0) (- sp 1e-4)))
         (setq in-pts (append in-pts
                        (list (list sx1 sy0) (list sx1 sy1) (list sx0 sy1)
                              (list sx0 (+ sy0 sp)) (list (- sx0 sp) (+ sy0 sp)))))
        )
        ((and (>= (- sy1 sy0) (- sp 1e-4)) (>= sx1 (- sx0 1e-4)))
         (setq in-pts (append in-pts
                        (list (list sx1 sy0) (list sx1 (+ sy0 sp))
                              (list (- sx0 sp) (+ sy0 sp)))))
        )
        (T
         (setq in-pts (append in-pts
                        (list (list (- sx0 sp) sy0) (list (- sx0 sp) (+ sy0 sp)))))
        )
      )
      (setq pts in-pts)
      (foreach ring out-rings
        (setq pts (append pts ring))
      )
      ;; 去除连续重合顶点
      (setq clean (list (car pts)) prev (car pts))
      (foreach p (cdr pts)
        (if (> (distance (hvac:2d p) (hvac:2d prev)) 1e-3)
          (progn
            (setq clean (cons p clean))
            (setq prev p)
          )
        )
      )
      (reverse clean)
    )
  )
)

(defun hvac:gen-snake-coil (x0 y0 x1 y1 sp / pts y dir)
  ;; 生成「蛇形(往复)」地暖盘管
  (setq pts nil y y0 dir 1)
  (while (<= y (+ y1 1.0))
    (if (= dir 1)
      (setq pts (append pts (list (list x0 y) (list x1 y))) dir -1)
      (setq pts (append pts (list (list x1 y) (list x0 y))) dir 1)
    )
    (setq y (+ y sp))
  )
  pts
)

(defun c:DNPG (/ pattern sp margin p1 p2 x0 y0 x1 y1 pts lay len-m area-m2 cen lbl warn)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Spiral Snake")
  (setq pattern (getkword "\n选择盘管形式 [回字形(Spiral)/蛇形(Snake)] <Spiral>: "))
  (if (null pattern) (setq pattern "Spiral"))
  (setq sp (cond ((getreal "\n输入盘管间距(mm, 常规150/200/250/300) <200>: ")) (200.0)))
  (setq margin (cond ((getreal "\n输入距墙边距(mm, 规范>=100) <150>: ")) (150.0)))
  (setq p1 (getpoint "\n指定地暖房间对角点 1: "))
  (if p1 (setq p2 (getcorner p1 "\n指定地暖房间对角点 2: ")))
  (if (and p1 p2)
    (progn
      (setq x0 (+ (min (car p1) (car p2)) margin)
            y0 (+ (min (cadr p1) (cadr p2)) margin)
            x1 (- (max (car p1) (car p2)) margin)
            y1 (- (max (cadr p1) (cadr p2)) margin))
      (if (or (<= (- x1 x0) sp) (<= (- y1 y0) sp))
        (princ "\n[DNPG] 选定区域过小，无法布置地暖盘管。")
        (progn
          (setq pts (if (= pattern "Snake")
                      (hvac:gen-snake-coil x0 y0 x1 y1 sp)
                      (hvac:gen-spiral-coil x0 y0 x1 y1 sp)))
          (setq lay (hvac:pipe-layer "DN"))
          (setq len-m (/ (hvac:poly-length pts nil) 1000.0))
          (setq area-m2 (/ (* (abs (- (car p2) (car p1))) (abs (- (cadr p2) (cadr p1)))) 1000000.0))
          (hvac:make-lwpoly pts nil lay (* 0.35 (float *hvac-scale*))
            (list '("TYPE" . "PIPE") '("SYS" . "DN") '("DN" . "20")
                  (cons "LEN" (hvac:num-str len-m 1))
                  (cons "AREA" (hvac:num-str area-m2 2))
                  (cons "SP" (itoa (fix sp)))))
          ;; 房间中心标注盘管参数
          (setq cen (hvac:midpt p1 p2))
          (setq warn (if (> len-m 120.0) " [超120m需分环!]" ""))
          (setq lbl (strcat "地暖 De20@" (itoa (fix sp)) "\\PL=" (hvac:num-str len-m 1)
                            "m  A=" (hvac:num-str area-m2 1) "m2" warn))
          (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
          (hvac:make-mtext cen lbl (* 0.8 (hvac:th)) (* 30.0 (hvac:th)) "H-ANNO" 5 nil)
          (princ (strcat "\n[DNPG] 地暖盘管完成: 面积 " (hvac:num-str area-m2 2)
                         " m2 | 管长 " (hvac:num-str len-m 1) " m | 间距 " (itoa (fix sp)) "mm" warn))
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 26: VRV - 多联机冷媒管与 Y 型分歧管快速绘制 (自动查表匹配铜管外径)
;; ----------------------------------------------------------------------------

(defun c:VRV (/ mode kw sizes liq gas p1 p2 pt pts ang lay r)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Pipe Branch IDU")
  (setq mode (getkword "\n多联机绘图 [冷媒管(Pipe)/Y型分歧管(Branch)/室内机(IDU)] <Pipe>: "))
  (if (null mode) (setq mode "Pipe"))
  (setq lay (hvac:pipe-layer "LM"))
  (cond
    ((= mode "Pipe")
     (setq kw (cond ((getreal "\n输入本段冷媒管下游总冷量(kW, 自动配铜管径) <14.0>: ")) (14.0)))
     (setq sizes (hvac:vrv-pipe-size kw) liq (car sizes) gas (cadr sizes))
     (princ (strcat "\nR410A 冷媒管自动选型: 液管 %%c" liq " / 气管 %%c" gas " mm"))
     (setq p1 (getpoint "\n指定冷媒管起点: "))
     (if p1
       (progn
         (setq pts (list (hvac:3d0 p1)))
         (while (setq pt (getpoint (last pts) "\n指定下一点 [回车结束]: "))
           (setq pts (append pts (list (hvac:3d0 pt))))
           (grdraw (nth (- (length pts) 2) pts) (last pts) 2 1)
         )
         (redraw)
         (if (>= (length pts) 2)
           (progn
             (hvac:make-lwpoly pts nil lay (* 0.45 (float *hvac-scale*))
               (list '("TYPE" . "PIPE") '("SYS" . "LM")
                     (cons "DN" (strcat liq "/" gas)) (cons "KW" (hvac:num-str kw 1))))
             ;; 管上自动标冷媒管径
             (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
             (hvac:make-text (hvac:midpt (nth 0 pts) (nth 1 pts))
                             (strcat "LM %%c" liq "/%%c" gas)
                             (* 0.8 (hvac:th)) (hvac:readable-ang (angle (nth 0 pts) (nth 1 pts)))
                             "H-ANNO" "C" nil)
             (princ "\n[VRV] 冷媒管绘制并标注完成。")
           )
         )
       )
     )
    )
    ((= mode "Branch")
     ;; 绘制规范 Y 型分歧管符号
     (setq pt (getpoint "\n指定分歧管插入点: "))
     (if pt
       (progn
         (setq ang (cond ((getangle pt "\n指定主干前进方向 <0>: ")) (0.0)))
         (setq r (* 2.5 (float *hvac-scale*)))
         (hvac:make-line (hvac:rot-pt (list (- r) 0.0) pt ang)
                         (hvac:rot-pt (list r 0.0) pt ang) lay
                         (list '("TYPE" . "WVALVE") '("SUB" . "REFNET") '("NAME" . "分歧管")))
         (hvac:make-line pt (hvac:rot-pt (list (* 0.8 r) (* 0.9 r)) pt ang) lay nil)
         (hvac:make-circle pt (* 0.32 r) lay nil)
         (princ "\n[VRV] Y 型分歧管已插入。")
       )
     )
    )
    ((= mode "IDU")
     (setq kw (cond ((getreal "\n输入多联机室内机制冷量(kW, 如2.8/3.6/5.6/7.1/9.0) <5.6>: ")) (5.6)))
     (while (setq pt (getpoint "\n指定VRV室内机中心 [回车结束]: "))
       (setq ang (cond ((getangle pt "\n指定朝向 <0>: ")) (0.0)))
       (hvac:make-rect-cen (hvac:3d0 pt) 1000.0 500.0 ang (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35) 0.0
         (list '("TYPE" . "EQUIP") '("SUB" . "VRV-IDU")
               (cons "NAME" (strcat "VRV-" (hvac:num-str kw 1) "kW"))
               (cons "SPEC" (strcat "Qc=" (hvac:num-str kw 1) "kW"))))
       (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
       (hvac:make-text (hvac:3d0 pt) (strcat "VRV-" (hvac:num-str kw 1))
                       (* 0.75 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "MC" nil)
     )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 27: SGZD - 管线交叉自动遮挡打断 / 跨接半圆弧 (全面支持 LINE 与 LWPOLYLINE!)
;; ----------------------------------------------------------------------------

(defun hvac:break-ent-cross (e-top e-bot mode gap / segs1 segs2 s1 s2 ip hit ed2 lay xd
                                                    p3 p4 ang pt-a pt-b seg-idx)
  (setq segs1 (hvac:ent-segments e-top)
        segs2 (hvac:ent-segments e-bot)
        hit nil)
  (foreach s1 segs1
    (foreach s2 segs2
      (if (null hit)
        (if (setq ip (inters (nth 0 s1) (nth 1 s1) (nth 0 s2) (nth 1 s2) T))
          (setq hit (list (hvac:3d0 ip) (nth 0 s2) (nth 1 s2) (nth 2 s2)))
        )
      )
    )
  )
  (if (null hit)
    0
    (progn
      (setq ip (nth 0 hit) p3 (nth 1 hit) p4 (nth 2 hit) seg-idx (nth 3 hit))
      (setq ed2 (entget e-bot) lay (cdr (assoc 8 ed2)) xd (hvac:xdata-get e-bot))
      (setq ang (angle p3 p4))
      (cond
        ((= (cdr (assoc 0 ed2)) "LINE")
         (if (and (> (distance (hvac:2d p3) (hvac:2d ip)) gap)
                  (> (distance (hvac:2d ip) (hvac:2d p4)) gap))
           (progn
             (setq pt-a (polar ip (+ ang *hvac-pi*) gap)
                   pt-b (polar ip ang gap))
             (entdel e-bot)
             (hvac:make-line p3 pt-a lay xd)
             (hvac:make-line pt-b p4 lay xd)
             (if (= mode "Arc")
               (hvac:make-arc ip gap ang (+ ang *hvac-pi*) lay nil)
             )
             1
           )
           -1
         )
        )
        ((= (cdr (assoc 0 ed2)) "LWPOLYLINE")
         (if (hvac:split-lwpoly-gap e-bot seg-idx ip gap)
           (progn
             (if (= mode "Arc")
               (hvac:make-arc ip gap ang (+ ang *hvac-pi*) lay nil)
             )
             1
           )
           -1
         )
        )
        (T 0)
      )
    )
  )
)

(defun c:SGZD (/ mode gap e-top e-bot rc)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Break Arc")
  (setq mode (getkword "\n交叉处理方式 [下管留隙打断(Break)/上管跨接半圆弧(Arc)] <Break>: "))
  (if (null mode) (setq mode "Break"))
  (setq gap (* 1.6 (float *hvac-scale*)))
  (princ (strcat "\n[SGZD] 断口半径=" (itoa (fix gap)) "mm (支持 LINE 与 LWPOLYLINE 多段线水管)。按回车退出。"))
  (while (and (setq e-top (car (entsel "\n1. 点选上方不断开管线 (LINE/LWPOLYLINE) [回车退出]: ")))
              (setq e-bot (car (entsel "\n2. 点选下方需要遮挡打断的管线 (LINE/LWPOLYLINE): "))))
    (setq rc (hvac:break-ent-cross e-top e-bot mode gap))
    (cond
      ((= rc 1)  (princ "\n  -> 已完成管线交叉遮挡打断(完整保留线宽、图层与工程属性)。"))
      ((= rc -1) (princ "\n  -> 交点离管线端点或拐点过近，已跳过。"))
      (T         (princ "\n  -> 两条管线未实际相交或不支持该图元类型。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 27B (新增): SGLJ - 水管支干管正交L型 / 45度斜接自动连接
;; ----------------------------------------------------------------------------

(defun c:SGLJ (/ mode pk-m ent-m xd sys dn el lay pw pt-s seg-info foot-pt ang-m
                 d-perp p-mid pts)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Ortho Ang45")
  (setq mode (getkword "\n水管连接形式 [正交垂接(Ortho)/45度斜接(Ang45)] <Ortho>: "))
  (if (null mode) (setq mode "Ortho"))
  (setq pk-m (entsel "\n请点选目标主水管 (LINE / LWPOLYLINE): "))
  (if pk-m
    (progn
      (setq ent-m (car pk-m) xd (hvac:xdata-get ent-m))
      (setq sys (if xd (hvac:alist-get "SYS" xd *hvac-pipe-sys*) *hvac-pipe-sys*))
      (setq dn  (if xd (atoi (hvac:alist-get "DN" xd (itoa *hvac-pipe-dn*))) *hvac-pipe-dn*))
      (setq el  (if xd (atof (hvac:alist-get "EL" xd (hvac:num-str *hvac-pipe-el* 2))) *hvac-pipe-el*))
      (setq lay (cdr (assoc 8 (entget ent-m))))
      (setq pw (* 0.45 (float *hvac-scale*)))
      (setq dn (cond ((getint (strcat "\n支管管径 DN <" (itoa (max 20 (/ dn 2))) ">: "))) ((max 20 (/ dn 2)))))
      (while (setq pt-s (getpoint "\n点选支管/末端设备接管起点 [回车结束]: "))
        (setq pt-s (hvac:3d0 pt-s))
        (setq seg-info (hvac:closest-seg-on-ent ent-m pt-s))
        (if seg-info
          (progn
            (setq foot-pt (nth 0 seg-info) ang-m (nth 1 seg-info))
            (setq d-perp (distance (hvac:2d pt-s) (hvac:2d foot-pt)))
            (if (> d-perp 20.0)
              (progn
                (if (= mode "Ang45")
                  (progn
                    ;; 45度斜入主管: 从末端垂直到距主管 min(d-perp*0.5, 400) 后 45度切入主管
                    (setq p-mid (polar foot-pt (angle foot-pt pt-s) (min (* 0.45 d-perp) 350.0)))
                    (setq foot-pt (polar foot-pt ang-m (min (* 0.45 d-perp) 350.0)))
                    (setq pts (list pt-s p-mid foot-pt))
                  )
                  (setq pts (list pt-s foot-pt))
                )
                (hvac:make-lwpoly pts nil lay pw (hvac:pipe-xdata sys dn el 0.002))
                ;; 连接三通节点实心圆点
                (hvac:make-circle foot-pt (* 0.45 (float *hvac-scale*)) lay nil)
                (princ (strcat "\n[SGLJ] 已完成支管连接 (" sys " DN" (itoa dn) ")。"))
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
;; 命令 28: SGTG - 穿墙/穿楼板套管与预留洞口绘制 (带 XDATA 供 TZKD 提资统计)
;; ----------------------------------------------------------------------------

(defun c:SGTG (/ otype sz-str el floor pt ang lay w h tag)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Duct RigidFlex Steel")
  (setq otype (getkword "\n选择洞口/套管类型 [风管预留洞(Duct)/防水套管(RigidFlex)/普通钢套管(Steel)] <Duct>: "))
  (if (null otype) (setq otype "Duct"))
  (setq floor (getstring "\n所在楼层(如 B1/1F/2F) <1F>: "))
  (if (= floor "") (setq floor "1F"))
  (setq el (cond ((getreal (strcat "\n洞口/套管中心标高(m) <" (hvac:num-str *hvac-duct-el* 2) ">: "))) (*hvac-duct-el*)))
  (setq lay (hvac:ensure-layer "H-OPEN" 6 "DASHED" 25))
  (if (= otype "Duct")
    (progn
      ;; 风管洞口自动在风管尺寸上各加 150mm 留洞余量
      (setq w (cond ((getreal (strcat "\n洞口宽度(mm, 含余量) <" (itoa (fix (+ *hvac-duct-w* 150.0))) ">: ")))
                    (+ *hvac-duct-w* 150.0)))
      (setq h (cond ((getreal (strcat "\n洞口高度(mm, 含余量) <" (itoa (fix (+ *hvac-duct-h* 150.0))) ">: ")))
                    (+ *hvac-duct-h* 150.0)))
      (setq sz-str (strcat (itoa (fix w)) "x" (itoa (fix h))))
      (setq tag (strcat "预留洞 " sz-str " H+" (hvac:num-str el 2)))
    )
    (progn
      (setq w (cond ((getreal (strcat "\n套管公称直径 DN(管径大两号) <" (itoa (+ *hvac-pipe-dn* 50)) ">: ")))
                    (float (+ *hvac-pipe-dn* 50))))
      (setq h w)
      (setq sz-str (strcat "DN" (itoa (fix w))))
      (setq tag (strcat (if (= otype "RigidFlex") "防水套管 " "钢套管 ") sz-str " H+" (hvac:num-str el 2)))
    )
  )
  (while (setq pt (getpoint "\n指定洞口/套管中心位置 [回车结束]: "))
    (setq ang (cond ((getangle pt "\n指定墙体走向角度 <0>: ")) (0.0)))
    (setq pt (hvac:3d0 pt))
    (if (= otype "Duct")
      (progn
        (hvac:make-rect-cen pt w 300.0 ang lay 0.0
          (list '("TYPE" . "OPEN") '("SUB" . "DUCT_OPEN") (cons "FLR" floor)
                (cons "SPEC" sz-str) (cons "EL" (hvac:num-str el 2))))
        (hvac:make-line (hvac:rot-pt (list (* -0.5 w) -150.0) pt ang)
                        (hvac:rot-pt (list (* 0.5 w) 150.0) pt ang) lay nil)
      )
      (progn
        (hvac:make-rect-cen pt 350.0 w ang lay 0.0
          (list '("TYPE" . "OPEN") (cons "SUB" otype) (cons "FLR" floor)
                (cons "SPEC" sz-str) (cons "EL" (hvac:num-str el 2))))
        (if (= otype "RigidFlex")
          ;; 止水翼环
          (hvac:make-line (hvac:rot-pt (list 0.0 (* -0.75 w)) pt ang)
                          (hvac:rot-pt (list 0.0 (* 0.75 w)) pt ang) lay nil)
        )
      )
    )
    (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
    (hvac:make-text (hvac:rot-pt (list 0.0 (+ (* 0.5 (max 300.0 w)) (* 0.8 (hvac:th)))) pt ang)
                    tag (* 0.8 (hvac:th)) (hvac:readable-ang ang) "H-ANNO" "C" nil)
  )
  (hvac:end-cmd)
)

(princ)
