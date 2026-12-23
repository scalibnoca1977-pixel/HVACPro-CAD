;;; ============================================================================
;;; HVACPro - 09_schematic.lsp
;;; 暖通系统图与原理图一键生成模块 (4个核心命令)
;;; 命令: XTPY(防排烟立管系统图), XTLRY(冷热源机房原理图),
;;;       XTCN(采暖/空调水立管系统图), XTVRV(多联机系统原理图)
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 命令 46: XTPY - 防排烟竖向立管系统图一键生成 (对标董师傅设计助手)
;; ----------------------------------------------------------------------------

(defun c:XTPY (/ stype floors flr-h q-tot vent-spec sys-tag pt sc lay ann-lay
                 x0 y0 dy i y-flr duct-sz shaft-str f-y)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "PY JY BF")
  (setq stype (getkword "\n系统类型 [机械排烟(PY)/机械加压送风(JY)/消防补风(BF)] <PY>: "))
  (if (null stype) (setq stype "PY"))
  (setq floors (max 2 (cond ((getint "\n系统负担总层数 <8>: ")) (8))))
  (setq flr-h (max 2.5 (cond ((getreal "\n标准层层高(m) <3.6>: ")) (3.6))))
  (setq q-tot (max 3000.0 (cond ((getreal "\n风机设计总风量(m3/h) <30000>: ")) (30000.0))))
  (setq sys-tag (getstring (strcat "\n系统编号(如 PY-1 / JY-1) <" stype "-1>: ")))
  (if (= sys-tag "") (setq sys-tag (strcat stype "-1")))
  (setq pt (getpoint "\n指定系统图左下角插入点: "))
  (if pt
    (progn
      (setq sc (float *hvac-scale*) x0 (car pt) y0 (cadr pt))
      (setq dy (* 16.0 sc)) ;; 图面每层绘制间距
      (setq lay (hvac:ensure-layer "H-SCHEM" 7 "Continuous" 30))
      (setq ann-lay (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18))
      (setq duct-sz (hvac:auto-size-rect-duct q-tot 15.0 0))
      (setq shaft-str (strcat (itoa (car duct-sz)) "x" (itoa (cadr duct-sz))))

      ;; 1. 楼层分隔虚线与标高文字
      (hvac:ensure-layer "H-DUCT-INS" 8 "DASHED" 15)
      (setq i 0)
      (while (<= i floors)
        (setq y-flr (+ y0 (* i dy)))
        (hvac:make-line (list x0 y-flr) (list (+ x0 (* 95.0 sc)) y-flr) "H-DUCT-INS" nil)
        (hvac:make-text (list (+ x0 (* 2.0 sc)) (+ y-flr (* 1.5 sc)))
                        (if (= i floors)
                          (strcat "屋面 +" (hvac:num-str (* i flr-h) 2))
                          (strcat (itoa (1+ i)) "F  +" (hvac:num-str (* i flr-h) 2))
                        )
                        (* 2.6 sc) 0.0 ann-lay "L" nil)
        (setq i (1+ i))
      )

      ;; 2. 竖向总风井 / 立风管 (双粗线示意)
      (setq f-y (+ y0 (* floors dy) (* 14.0 sc)))
      (hvac:make-line (list (+ x0 (* 36.0 sc)) (+ y0 (* 3.0 sc)))
                      (list (+ x0 (* 36.0 sc)) f-y) (hvac:duct-layer stype) nil)
      (hvac:make-line (list (+ x0 (* 41.0 sc)) (+ y0 (* 3.0 sc)))
                      (list (+ x0 (* 41.0 sc)) f-y) (hvac:duct-layer stype) nil)
      (hvac:make-line (list (+ x0 (* 36.0 sc)) (+ y0 (* 3.0 sc)))
                      (list (+ x0 (* 41.0 sc)) (+ y0 (* 3.0 sc))) (hvac:duct-layer stype) nil)

      ;; 3. 各层支管、阀门与风口
      (setq i 0)
      (while (< i floors)
        (setq y-flr (+ y0 (* i dy) (* 9.0 sc)))
        ;; 支管向右引出
        (hvac:make-line (list (+ x0 (* 41.0 sc)) y-flr)
                        (list (+ x0 (* 66.0 sc)) y-flr) (hvac:duct-layer stype) nil)
        ;; 阀门符号 (常闭排烟阀 / 加压送风口)
        (hvac:make-rect-cen (list (+ x0 (* 52.0 sc)) y-flr 0.0) (* 4.5 sc) (* 3.2 sc) 0.0
                            (hvac:ensure-layer "H-VALVE" 1 "Continuous" 25) 0.0 nil)
        (hvac:make-line (list (+ x0 (* 49.75 sc)) (- y-flr (* 1.6 sc)))
                        (list (+ x0 (* 54.25 sc)) (+ y-flr (* 1.6 sc))) "H-VALVE" nil)
        ;; 风口末端方框
        (hvac:make-rect-cen (list (+ x0 (* 69.0 sc)) y-flr 0.0) (* 6.0 sc) (* 4.0 sc) 0.0
                            (hvac:ensure-layer "H-DIFF" 4 "Continuous" 25) 0.0 nil)
        (hvac:make-text (list (+ x0 (* 74.0 sc)) y-flr)
                        (cond
                          ((= stype "PY") "280℃排烟防火阀 + 常闭排烟口")
                          ((= stype "JY") "常闭加压送风口(前室) / 自垂百叶(楼梯间)")
                          (T              "70℃防火阀 + 机械补风口")
                        )
                        (* 2.2 sc) 0.0 ann-lay "ML" nil)
        (setq i (1+ i))
      )

      ;; 4. 屋顶风机、入口防火阀与消声器
      (hvac:make-rect-cen (list (+ x0 (* 38.5 sc)) (+ y0 (* floors dy) (* 6.0 sc)) 0.0)
                          (* 7.0 sc) (* 4.0 sc) 0.0 "H-VALVE" 0.0 nil)
      (hvac:make-text (list (+ x0 (* 45.0 sc)) (+ y0 (* floors dy) (* 6.0 sc)))
                      (if (= stype "PY") "280℃排烟防火阀(连锁停风机)" "70℃防火阀(连锁停风机)")
                      (* 2.3 sc) 0.0 ann-lay "ML" nil)
      ;; 屋顶风机圆符号
      (hvac:make-circle (list (+ x0 (* 38.5 sc)) (+ f-y (* 6.0 sc)) 0.0) (* 6.0 sc)
                        (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35) nil)
      (hvac:make-text (list (+ x0 (* 47.0 sc)) (+ f-y (* 6.0 sc)))
                      (strcat sys-tag " 风机 L=" (itoa (fix q-tot)) "m3/h  井道/主管 " shaft-str)
                      (* 2.8 sc) 0.0 ann-lay "ML" nil)
      ;; 加压系统旁通泄压阀提示
      (if (= stype "JY")
        (hvac:make-text (list (+ x0 (* 47.0 sc)) (+ f-y (* 1.5 sc)))
                        "设压差传感器与旁通泄压阀(楼梯间40~50Pa/前室25~30Pa)"
                        (* 2.2 sc) 0.0 ann-lay "ML" nil)
      )

      ;; 5. 图名标题
      (hvac:make-text (list (+ x0 (* 47.0 sc)) (- y0 (* 8.0 sc)))
                      (strcat sys-tag " 防排烟竖向系统原理图 (共" (itoa floors) "层)")
                      (* 4.0 sc) 0.0 ann-lay "C" nil)
      (princ (strcat "\n[XTPY] 已生成 " sys-tag " 竖向防排烟系统图。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 47: XTLRY - 空调冷热源机房水系统原理图一键生成
;; ----------------------------------------------------------------------------

(defun c:XTLRY (/ n-ch pt sc x0 y0 i yc lay-g lay-h lay-q lay-qh lay-eq lay-ann)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq n-ch (hvac:clamp (cond ((getint "\n冷水机组台数 (1~4台) <2>: ")) (2)) 1 4))
  (setq pt (getpoint "\n指定冷热源原理图左下角插入点: "))
  (if pt
    (progn
      (setq sc (float *hvac-scale*) x0 (car pt) y0 (cadr pt))
      (setq lay-g (hvac:pipe-layer "LDG") lay-h (hvac:pipe-layer "LDH")
            lay-q (hvac:pipe-layer "LQG") lay-qh (hvac:pipe-layer "LQH")
            lay-eq (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35)
            lay-ann (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18))

      ;; 1. 绘制冷水机组 + 对应冷冻泵 + 冷却泵 + 冷却塔
      (setq i 0)
      (while (< i n-ch)
        (setq yc (+ y0 (* (+ i 1) (* 24.0 sc))))
        ;; 冷却塔 (左)
        (hvac:make-rect-cen (list (+ x0 (* 12.0 sc)) yc 0.0) (* 14.0 sc) (* 12.0 sc) 0.0 lay-eq 0.0 nil)
        (hvac:make-text (list (+ x0 (* 12.0 sc)) yc) (strcat "CT-" (itoa (1+ i))) (* 2.6 sc) 0.0 lay-ann "MC" nil)
        ;; 冷却泵
        (hvac:make-circle (list (+ x0 (* 34.0 sc)) (- yc (* 4.0 sc)) 0.0) (* 3.2 sc) lay-eq nil)
        (hvac:make-text (list (+ x0 (* 34.0 sc)) (- yc (* 9.5 sc))) (strcat "CWP-" (itoa (1+ i))) (* 2.1 sc) 0.0 lay-ann "C" nil)
        ;; 冷水机组 (中)
        (hvac:make-rect-cen (list (+ x0 (* 64.0 sc)) yc 0.0) (* 24.0 sc) (* 13.0 sc) 0.0 lay-eq 0.0 nil)
        (hvac:make-text (list (+ x0 (* 64.0 sc)) yc) (strcat "冷水机组 CH-" (itoa (1+ i))) (* 2.5 sc) 0.0 lay-ann "MC" nil)
        ;; 冷冻泵 (右)
        (hvac:make-circle (list (+ x0 (* 96.0 sc)) (- yc (* 4.0 sc)) 0.0) (* 3.2 sc) lay-eq nil)
        (hvac:make-text (list (+ x0 (* 96.0 sc)) (- yc (* 9.5 sc))) (strcat "CHWP-" (itoa (1+ i))) (* 2.1 sc) 0.0 lay-ann "C" nil)
        ;; 冷却供回水连接线
        (hvac:make-line (list (+ x0 (* 19.0 sc)) (+ yc (* 4.0 sc))) (list (+ x0 (* 52.0 sc)) (+ yc (* 4.0 sc))) lay-q nil)
        (hvac:make-line (list (+ x0 (* 19.0 sc)) (- yc (* 4.0 sc))) (list (+ x0 (* 30.8 sc)) (- yc (* 4.0 sc))) lay-qh nil)
        (hvac:make-line (list (+ x0 (* 37.2 sc)) (- yc (* 4.0 sc))) (list (+ x0 (* 52.0 sc)) (- yc (* 4.0 sc))) lay-qh nil)
        ;; 冷冻供回水连接线至总管
        (hvac:make-line (list (+ x0 (* 76.0 sc)) (+ yc (* 4.0 sc))) (list (+ x0 (* 118.0 sc)) (+ yc (* 4.0 sc))) lay-g nil)
        (hvac:make-line (list (+ x0 (* 76.0 sc)) (- yc (* 4.0 sc))) (list (+ x0 (* 92.8 sc)) (- yc (* 4.0 sc))) lay-h nil)
        (hvac:make-line (list (+ x0 (* 99.2 sc)) (- yc (* 4.0 sc))) (list (+ x0 (* 126.0 sc)) (- yc (* 4.0 sc))) lay-h nil)
        (setq i (1+ i))
      )

      ;; 2. 分水器 / 集水器 (右侧)
      (setq yc (+ y0 (* (+ n-ch 1) (* 12.0 sc))))
      (hvac:make-line (list (+ x0 (* 118.0 sc)) (+ y0 (* 20.0 sc)))
                      (list (+ x0 (* 118.0 sc)) (+ y0 (* n-ch (* 24.0 sc)) (* 8.0 sc))) lay-g nil)
      (hvac:make-line (list (+ x0 (* 126.0 sc)) (+ y0 (* 20.0 sc)))
                      (list (+ x0 (* 126.0 sc)) (+ y0 (* n-ch (* 24.0 sc)) (* 8.0 sc))) lay-h nil)
      ;; 分水器箱体
      (hvac:make-rect-cen (list (+ x0 (* 144.0 sc)) (+ yc (* 10.0 sc)) 0.0) (* 16.0 sc) (* 8.0 sc) 0.0 lay-eq 0.0 nil)
      (hvac:make-text (list (+ x0 (* 144.0 sc)) (+ yc (* 10.0 sc))) "分水器" (* 2.5 sc) 0.0 lay-ann "MC" nil)
      (hvac:make-line (list (+ x0 (* 118.0 sc)) (+ yc (* 10.0 sc))) (list (+ x0 (* 136.0 sc)) (+ yc (* 10.0 sc))) lay-g nil)
      ;; 集水器箱体
      (hvac:make-rect-cen (list (+ x0 (* 144.0 sc)) (- yc (* 10.0 sc)) 0.0) (* 16.0 sc) (* 8.0 sc) 0.0 lay-eq 0.0 nil)
      (hvac:make-text (list (+ x0 (* 144.0 sc)) (- yc (* 10.0 sc))) "集水器" (* 2.5 sc) 0.0 lay-ann "MC" nil)
      (hvac:make-line (list (+ x0 (* 126.0 sc)) (- yc (* 10.0 sc))) (list (+ x0 (* 136.0 sc)) (- yc (* 10.0 sc))) lay-h nil)
      ;; 压差旁通管
      (hvac:make-line (list (+ x0 (* 144.0 sc)) (+ yc (* 6.0 sc))) (list (+ x0 (* 144.0 sc)) (- yc (* 6.0 sc)))
                      (hvac:ensure-layer "H-VALVE" 1 "Continuous" 25) nil)
      (hvac:make-text (list (+ x0 (* 154.0 sc)) yc) "电动压差旁通阀" (* 2.2 sc) 0.0 lay-ann "ML" nil)
      ;; 末端供回出线
      (hvac:make-line (list (+ x0 (* 152.0 sc)) (+ yc (* 10.0 sc))) (list (+ x0 (* 176.0 sc)) (+ yc (* 10.0 sc))) lay-g nil)
      (hvac:make-line (list (+ x0 (* 152.0 sc)) (- yc (* 10.0 sc))) (list (+ x0 (* 176.0 sc)) (- yc (* 10.0 sc))) lay-h nil)
      (hvac:make-text (list (+ x0 (* 177.0 sc)) (+ yc (* 10.0 sc))) "至空调末端供水(7℃)" (* 2.3 sc) 0.0 lay-ann "ML" nil)
      (hvac:make-text (list (+ x0 (* 177.0 sc)) (- yc (* 10.0 sc))) "空调末端回水(12℃)" (* 2.3 sc) 0.0 lay-ann "ML" nil)

      ;; 3. 定压补水装置 (底部接回水总管)
      (hvac:make-rect-cen (list (+ x0 (* 126.0 sc)) (+ y0 (* 6.0 sc)) 0.0) (* 18.0 sc) (* 8.0 sc) 0.0 lay-eq 0.0 nil)
      (hvac:make-text (list (+ x0 (* 126.0 sc)) (+ y0 (* 6.0 sc))) "定压补水装置" (* 2.3 sc) 0.0 lay-ann "MC" nil)
      (hvac:make-line (list (+ x0 (* 126.0 sc)) (+ y0 (* 10.0 sc))) (list (+ x0 (* 126.0 sc)) (+ y0 (* 20.0 sc))) lay-h nil)

      ;; 标题
      (hvac:make-text (list (+ x0 (* 90.0 sc)) (- y0 (* 8.0 sc)))
                      (strcat "空调冷热源机房水系统原理图 (" (itoa n-ch) "台冷机一次泵系统)")
                      (* 4.0 sc) 0.0 lay-ann "C" nil)
      (princ "\n[XTLRY] 空调冷热源机房水系统原理图已生成。")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 48: XTCN - 采暖 / 空调水立管系统展开图一键生成
;; ----------------------------------------------------------------------------

(defun c:XTCN (/ stype floors risers pt sc x0 y0 dy dx r f yr xr lay-g lay-h lay-ann)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "AC Heat")
  (setq stype (getkword "\n系统类型 [空调水(AC)/采暖水(Heat)] <AC>: "))
  (if (null stype) (setq stype "AC"))
  (setq floors (max 2 (cond ((getint "\n建筑层数 <6>: ")) (6))))
  (setq risers (max 1 (cond ((getint "\n立管组数 <3>: ")) (3))))
  (setq pt (getpoint "\n指定水系统立管图左下角插入点: "))
  (if pt
    (progn
      (setq sc (float *hvac-scale*) x0 (car pt) y0 (cadr pt))
      (setq dy (* 15.0 sc) dx (* 32.0 sc))
      (setq lay-g (hvac:pipe-layer (if (= stype "AC") "LDG" "CNG"))
            lay-h (hvac:pipe-layer (if (= stype "AC") "LDH" "CNH"))
            lay-ann (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18))
      (hvac:ensure-layer "H-VALVE" 1 "Continuous" 25)

      ;; 楼层线
      (hvac:ensure-layer "H-DUCT-INS" 8 "DASHED" 15)
      (setq f 0)
      (while (<= f floors)
        (setq yr (+ y0 (* f dy)))
        (hvac:make-line (list x0 yr) (list (+ x0 (* (+ risers 1) dx)) yr) "H-DUCT-INS" nil)
        (if (< f floors)
          (hvac:make-text (list (+ x0 (* 2.0 sc)) (+ yr (* 2.0 sc))) (strcat (itoa (1+ f)) "F")
                          (* 2.5 sc) 0.0 lay-ann "L" nil)
        )
        (setq f (1+ f))
      )

      ;; 底部供回水水平总干管
      (hvac:make-line (list (+ x0 (* 12.0 sc)) (- y0 (* 4.0 sc)))
                      (list (+ x0 (* risers dx) (* 12.0 sc)) (- y0 (* 4.0 sc))) lay-g nil)
      (hvac:make-line (list (+ x0 (* 12.0 sc)) (- y0 (* 8.0 sc)))
                      (list (+ x0 (* risers dx) (* 12.0 sc)) (- y0 (* 8.0 sc))) lay-h nil)

      ;; 各组双管立管 + 每层支路与末端
      (setq r 1)
      (while (<= r risers)
        (setq xr (+ x0 (* r dx)))
        ;; 供水立管 / 回水立管
        (hvac:make-line (list xr (- y0 (* 4.0 sc))) (list xr (+ y0 (* floors dy) (* 4.0 sc))) lay-g nil)
        (hvac:make-line (list (+ xr (* 4.0 sc)) (- y0 (* 8.0 sc)))
                        (list (+ xr (* 4.0 sc)) (+ y0 (* floors dy) (* 4.0 sc))) lay-h nil)
        ;; 顶部自动排气阀
        (hvac:make-circle (list xr (+ y0 (* floors dy) (* 5.5 sc)) 0.0) (* 1.5 sc) "H-VALVE" nil)
        (hvac:make-circle (list (+ xr (* 4.0 sc)) (+ y0 (* floors dy) (* 5.5 sc)) 0.0) (* 1.5 sc) "H-VALVE" nil)
        ;; 立管编号
        (hvac:make-text (list (+ xr (* 2.0 sc)) (+ y0 (* floors dy) (* 9.0 sc)))
                        (strcat (if (= stype "AC") "KL-" "NL-") (itoa r))
                        (* 2.6 sc) 0.0 lay-ann "C" nil)
        ;; 每层支管 + 盘管/散热器符号
        (setq f 0)
        (while (< f floors)
          (setq yr (+ y0 (* f dy) (* 7.5 sc)))
          (hvac:make-line (list xr (+ yr (* 2.0 sc))) (list (+ xr (* 14.0 sc)) (+ yr (* 2.0 sc))) lay-g nil)
          (hvac:make-line (list (+ xr (* 4.0 sc)) (- yr (* 2.0 sc))) (list (+ xr (* 14.0 sc)) (- yr (* 2.0 sc))) lay-h nil)
          (hvac:make-rect-cen (list (+ xr (* 17.5 sc)) yr 0.0) (* 7.0 sc) (* 5.5 sc) 0.0
                              (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35) 0.0 nil)
          (hvac:make-text (list (+ xr (* 17.5 sc)) yr) (if (= stype "AC") "FCU" "散热器")
                          (* 1.8 sc) 0.0 lay-ann "MC" nil)
          (setq f (1+ f))
        )
        (setq r (1+ r))
      )
      (hvac:make-text (list (+ x0 (* 0.5 (* (+ risers 1) dx))) (- y0 (* 15.0 sc)))
                      (strcat (if (= stype "AC") "空调水" "采暖水") "立管系统原理图")
                      (* 4.0 sc) 0.0 lay-ann "C" nil)
      (princ "\n[XTCN] 水系统立管原理图已生成。")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 49: XTVRV - 多联机 (VRV/VRF) 系统原理图一键生成 (自动计算各段冷媒管径)
;; ----------------------------------------------------------------------------

(defun c:XTVRV (/ floors idu-per-flr kw-each tot-kw pt sc x0 y0 dy f j yr xr
                  rem-kw sz lay-lm lay-eq lay-ann)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq floors (max 1 (cond ((getint "\n系统连接层数 <4>: ")) (4))))
  (setq idu-per-flr (max 1 (cond ((getint "\n每层室内机台数 <3>: ")) (3))))
  (setq kw-each (max 1.5 (cond ((getreal "\n单台室内机制冷量(kW) <5.6>: ")) (5.6))))
  (setq tot-kw (* floors idu-per-flr kw-each))
  (setq pt (getpoint "\n指定多联机原理图左下角插入点: "))
  (if pt
    (progn
      (setq sc (float *hvac-scale*) x0 (car pt) y0 (cadr pt))
      (setq dy (* 16.0 sc))
      (setq lay-lm (hvac:pipe-layer "LM")
            lay-eq (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35)
            lay-ann (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18))

      ;; 屋顶室外机 ODU
      (hvac:make-rect-cen (list (+ x0 (* 22.0 sc)) (+ y0 (* floors dy) (* 12.0 sc)) 0.0)
                          (* 18.0 sc) (* 10.0 sc) 0.0 lay-eq 0.0 nil)
      (hvac:make-text (list (+ x0 (* 22.0 sc)) (+ y0 (* floors dy) (* 12.0 sc)))
                      (strcat "ODU " (hvac:num-str tot-kw 1) "kW") (* 2.5 sc) 0.0 lay-ann "MC" nil)

      ;; 主冷媒立管
      (hvac:make-line (list (+ x0 (* 22.0 sc)) (+ y0 (* 6.0 sc)))
                      (list (+ x0 (* 22.0 sc)) (+ y0 (* floors dy) (* 7.0 sc))) lay-lm nil)

      ;; 逐层支管 + 分歧管 + 室内机 + 自动标注液/气管径
      (setq f 0)
      (while (< f floors)
        (setq yr (+ y0 (* f dy) (* 6.0 sc)))
        (setq rem-kw (* (- floors f) idu-per-flr kw-each))
        (setq sz (hvac:vrv-pipe-size rem-kw))
        ;; 立管管径标注
        (hvac:make-text (list (+ x0 (* 19.5 sc)) (+ yr (* 6.0 sc)))
                        (strcat "%%c" (car sz) "/%%c" (cadr sz))
                        (* 2.0 sc) 0.0 lay-ann "MR" nil)
        ;; 层分支主干
        (hvac:make-circle (list (+ x0 (* 22.0 sc)) yr 0.0) (* 1.6 sc) lay-lm nil)
        (hvac:make-line (list (+ x0 (* 22.0 sc)) yr)
                        (list (+ x0 (* (+ 22.0 (* idu-per-flr 20.0)) sc)) yr) lay-lm nil)
        (hvac:make-text (list (+ x0 (* 4.0 sc)) yr) (strcat (itoa (1+ f)) "F") (* 2.6 sc) 0.0 lay-ann "ML" nil)
        ;; 本层各室内机
        (setq j 1)
        (while (<= j idu-per-flr)
          (setq xr (+ x0 (* (+ 22.0 (* j 20.0)) sc)))
          (hvac:make-circle (list (- xr (* 6.0 sc)) yr 0.0) (* 1.2 sc) lay-lm nil)
          (hvac:make-line (list (- xr (* 6.0 sc)) yr) (list (- xr (* 6.0 sc)) (+ yr (* 4.5 sc))) lay-lm nil)
          (hvac:make-rect-cen (list (- xr (* 6.0 sc)) (+ yr (* 7.5 sc)) 0.0) (* 11.0 sc) (* 6.0 sc) 0.0 lay-eq 0.0 nil)
          (hvac:make-text (list (- xr (* 6.0 sc)) (+ yr (* 7.5 sc)))
                          (strcat (hvac:num-str kw-each 1) "kW") (* 2.0 sc) 0.0 lay-ann "MC" nil)
          (setq j (1+ j))
        )
        (setq f (1+ f))
      )

      (hvac:make-text (list (+ x0 (* 45.0 sc)) (- y0 (* 6.0 sc)))
                      (strcat "VRV 多联机空调系统原理图 (共" (itoa (* floors idu-per-flr))
                              "台室内机, 总冷量 " (hvac:num-str tot-kw 1) "kW)")
                      (* 3.8 sc) 0.0 lay-ann "C" nil)
      (princ (strcat "\n[XTVRV] 已生成多联机系统原理图 (总容量 " (hvac:num-str tot-kw 1) "kW)。"))
    )
  )
  (hvac:end-cmd)
)

(princ)
