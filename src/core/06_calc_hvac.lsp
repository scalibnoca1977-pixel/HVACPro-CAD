;;; ============================================================================
;;; HVACPro - 06_calc_hvac.lsp
;;; 暖通空调专业工程计算模块 (5大核心计算器)
;;; 命令: FLJS(风管水力), SLJS(水管水力), FHJS(冷热负荷), HXJS(焓湿图), SBJS(水泵风机水箱)
;;; 所有对话框回调均采用顶层命名函数，彻底杜绝跨平台嵌套 defun 作用域问题
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 命令 29: FLJS - 风管水力计算与 GB 50243 标准截面自动选型计算器
;; ----------------------------------------------------------------------------

(defun hvac:fljs-update (auto-flag / sz r dp-f dp-l dp-tot thk)
  (setq *hvac-fl-q*    (max 10.0 (atof (get_tile "fl_q")))
        *hvac-fl-vmax* (max 0.5 (atof (get_tile "fl_vmax")))
        *hvac-fl-shp*  (if (= (get_tile "fl_round") "1") "ROUND" "RECT")
        *hvac-fl-len*  (max 0.0 (atof (get_tile "fl_len")))
        *hvac-fl-zeta* (max 0.0 (atof (get_tile "fl_zeta")))
        *hvac-fl-pcls* (nth (atoi (get_tile "fl_pcls")) '("LOW" "MED" "HIGH")))
  (if auto-flag
    (if (= *hvac-fl-shp* "ROUND")
      (progn
        (setq *hvac-fl-w* (float (hvac:auto-size-round-duct *hvac-fl-q* *hvac-fl-vmax*))
              *hvac-fl-h* *hvac-fl-w*)
        (set_tile "fl_w" (itoa (fix *hvac-fl-w*)))
        (set_tile "fl_h" (itoa (fix *hvac-fl-h*)))
      )
      (progn
        (setq sz (hvac:auto-size-rect-duct *hvac-fl-q* *hvac-fl-vmax* 0))
        (setq *hvac-fl-w* (float (car sz)) *hvac-fl-h* (float (cadr sz)))
        (set_tile "fl_w" (itoa (fix *hvac-fl-w*)))
        (set_tile "fl_h" (itoa (fix *hvac-fl-h*)))
      )
    )
    (setq *hvac-fl-w* (max 100.0 (atof (get_tile "fl_w")))
          *hvac-fl-h* (max 100.0 (atof (get_tile "fl_h"))))
  )
  (setq r (hvac:calc-duct-hydraulics *hvac-fl-q* *hvac-fl-shp* *hvac-fl-w* *hvac-fl-h* 0.15))
  (setq thk (hvac:std-duct-thickness (if (= *hvac-fl-shp* "ROUND") *hvac-fl-w* (max *hvac-fl-w* *hvac-fl-h*)) *hvac-fl-pcls*))
  (setq dp-f (* (cdr (assoc "RM" r)) *hvac-fl-len*)
        dp-l (* *hvac-fl-zeta* (cdr (assoc "PD" r)))
        dp-tot (+ dp-f dp-l))
  (setq *hvac-fl-res*
    (list (cons "Q" *hvac-fl-q*) (cons "SHAPE" *hvac-fl-shp*) (cons "W" *hvac-fl-w*) (cons "H" *hvac-fl-h*)
          (cons "V" (cdr (assoc "V" r))) (cons "DE" (cdr (assoc "DE" r)))
          (cons "RM" (cdr (assoc "RM" r))) (cons "PD" (cdr (assoc "PD" r)))
          (cons "DPF" dp-f) (cons "DPL" dp-l) (cons "DPT" dp-tot) (cons "THK" thk)))
  (set_tile "fl_out1" (strcat "实际风速 v=" (hvac:num-str (cdr (assoc "V" r)) 2)
                              " m/s | 当量直径 de=" (hvac:num-str (cdr (assoc "DE" r)) 0) " mm"))
  (set_tile "fl_out2" (strcat "比摩阻 Rm=" (hvac:num-str (cdr (assoc "RM" r)) 2)
                              " Pa/m | 动压 Pd=" (hvac:num-str (cdr (assoc "PD" r)) 1) " Pa"))
  (set_tile "fl_out3" (strcat "沿程=" (hvac:num-str dp-f 1) "Pa + 局部="
                              (hvac:num-str dp-l 1) "Pa = 总阻 " (hvac:num-str dp-tot 1)
                              " Pa | 钢板厚 " (hvac:num-str thk 2) "mm"))
)

(defun c:FLJS (/ dcl-id res pt out-rows q vmax sz r)
  (hvac:init-defaults)
  (setq *hvac-fl-q* *hvac-duct-q* *hvac-fl-vmax* 7.0 *hvac-fl-shp* "RECT"
        *hvac-fl-w* *hvac-duct-w* *hvac-fl-h* *hvac-duct-h*
        *hvac-fl-len* 20.0 *hvac-fl-zeta* 3.0 *hvac-fl-pcls* "LOW" *hvac-fl-res* nil)
  (setq dcl-id (hvac:open-dialog "hvac_calc_duct"))
  (if dcl-id
    (progn
      (hvac:populate-list "fl_pcls" '("低压系统 (P<=500Pa)" "中压系统 (500~1500Pa)" "高压/排烟系统 (P>1500Pa)"))
      (set_tile "fl_pcls" "0")
      (set_tile "fl_q" (itoa (fix *hvac-fl-q*)))
      (set_tile "fl_vmax" (hvac:num-str *hvac-fl-vmax* 1))
      (set_tile "fl_rect" "1")
      (set_tile "fl_w" (itoa (fix *hvac-fl-w*)))
      (set_tile "fl_h" (itoa (fix *hvac-fl-h*)))
      (set_tile "fl_len" (hvac:num-str *hvac-fl-len* 1))
      (set_tile "fl_zeta" (hvac:num-str *hvac-fl-zeta* 1))
      (hvac:fljs-update nil)
      (action_tile "btn_auto"  "(hvac:fljs-update T)")
      (action_tile "btn_check" "(hvac:fljs-update nil)")
      (action_tile "btn_apply" "(hvac:fljs-update nil) (done_dialog 2)")
      (action_tile "btn_table" "(hvac:fljs-update nil) (done_dialog 3)")
      (action_tile "cancel"    "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (cond
        ((= res 2)
         (setq *hvac-duct-w* *hvac-fl-w* *hvac-duct-h* *hvac-fl-h*
               *hvac-duct-q* *hvac-fl-q* *hvac-duct-shape* *hvac-fl-shp*)
         (princ (strcat "\n[FLJS] 已将计算截面 " (itoa (fix *hvac-fl-w*)) "x" (itoa (fix *hvac-fl-h*))
                        " 应用到 FD 绘图默认参数。"))
        )
        ((and (= res 3) *hvac-fl-res*)
         (hvac:begin-cmd)
         (setq pt (getpoint "\n指定风管水力计算表插入点: "))
         (if pt
           (progn
             (setq out-rows
               (list
                 (list (if (= *hvac-fl-shp* "ROUND") (strcat "D" (itoa (fix *hvac-fl-w*)))
                         (strcat (itoa (fix *hvac-fl-w*)) "x" (itoa (fix *hvac-fl-h*))))
                       (itoa (fix *hvac-fl-q*))
                       (hvac:num-str (cdr (assoc "V" *hvac-fl-res*)) 2)
                       (hvac:num-str (cdr (assoc "DE" *hvac-fl-res*)) 0)
                       (hvac:num-str (cdr (assoc "RM" *hvac-fl-res*)) 2)
                       (hvac:num-str (cdr (assoc "PD" *hvac-fl-res*)) 1)
                       (hvac:num-str (cdr (assoc "DPT" *hvac-fl-res*)) 1)
                       (hvac:num-str (cdr (assoc "THK" *hvac-fl-res*)) 2))
               )
             )
             (hvac:draw-table pt "风管水力计算表 (GB 50243-2016)"
               '("风管规格" "风量m3/h" "风速m/s" "当量mm" "比摩阻Pa/m" "动压Pa" "总阻Pa" "板厚mm")
               '(24 20 18 16 22 16 18 16) out-rows "H-TABLE")
             (princ "\n[FLJS] 风管水力计算表已生成。")
           )
         )
         (hvac:end-cmd)
        )
      )
    )
    (progn
      (setq q (cond ((getreal "\n输入风量 Q(m3/h) <5000>: ")) (5000.0)))
      (setq vmax (cond ((getreal "\n控制风速 vmax(m/s) <7.0>: ")) (7.0)))
      (setq sz (hvac:auto-size-rect-duct q vmax 0))
      (setq r (hvac:calc-duct-hydraulics q "RECT" (car sz) (cadr sz) 0.15))
      (princ (strcat "\n[FLJS] 推荐矩形风管: " (itoa (car sz)) "x" (itoa (cadr sz))
                     " | v=" (hvac:num-str (cdr (assoc "V" r)) 2)
                     " m/s | Rm=" (hvac:num-str (cdr (assoc "RM" r)) 2)
                     " Pa/m | 钢板厚=" (hvac:num-str (hvac:std-duct-thickness (max (car sz) (cadr sz)) "LOW") 2) " mm"))
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 30: SLJS - 空调/采暖水管水力计算与管径自动选型计算器
;; ----------------------------------------------------------------------------

(defun hvac:sljs-update (auto-flag / r dp-f dp-l dp-tot new-kw new-dt new-flow)
  (setq new-kw   (max 0.0 (atof (get_tile "sl_kw")))
        new-dt   (max 1.0 (atof (get_tile "sl_dt")))
        new-flow (atof (get_tile "sl_flow"))
        *hvac-sl-mat*  (if (= (get_tile "sl_plastic") "1") "PLASTIC" "STEEL")
        *hvac-sl-temp* (if (= (get_tile "sl_hot") "1") 50.0 10.0)
        *hvac-sl-len*  (max 0.0 (atof (get_tile "sl_len")))
        *hvac-sl-zeta* (max 0.0 (atof (get_tile "sl_zeta"))))
  ;; 仅当用户修改了负荷或温差，或首次计算且流量未手动改动时，才由负荷重算流量
  (cond
    ((and (> new-kw 0.0)
          (or (/= new-kw *hvac-sl-kw*) (/= new-dt *hvac-sl-dt*) (<= new-flow 0.01)))
     (setq *hvac-sl-kw* new-kw *hvac-sl-dt* new-dt)
     (setq *hvac-sl-flow* (hvac:load-to-flow *hvac-sl-kw* *hvac-sl-dt*))
     (set_tile "sl_flow" (hvac:num-str *hvac-sl-flow* 2))
    )
    ((> new-flow 0.01)
     (setq *hvac-sl-flow* new-flow)
     (if (= new-kw 0.0)
       (setq *hvac-sl-kw* 0.0)
       ;; 用户手动修改了流量时同步反算对应冷/热负荷
       (progn
         (setq *hvac-sl-kw* (/ (* *hvac-sl-flow* new-dt 4.186) 3.6))
         (set_tile "sl_kw" (hvac:num-str *hvac-sl-kw* 1))
       )
     )
     (setq *hvac-sl-dt* new-dt)
    )
    (T
     (setq *hvac-sl-flow* (max 0.05 new-flow))
    )
  )
  (setq *hvac-sl-flow* (max 0.05 *hvac-sl-flow*))
  (if auto-flag
    (progn
      (setq r (hvac:auto-size-pipe *hvac-sl-flow* *hvac-sl-mat* *hvac-sl-temp* 300.0))
      (setq *hvac-sl-dn* (cdr (assoc "DN" r)))
      (set_tile "sl_dn" (itoa *hvac-sl-dn*))
    )
    (progn
      (setq *hvac-sl-dn* (max 15 (atoi (get_tile "sl_dn"))))
      (setq r (hvac:calc-pipe-hydraulics *hvac-sl-flow* *hvac-sl-dn* *hvac-sl-mat* *hvac-sl-temp*))
    )
  )
  (setq dp-f (* (cdr (assoc "RM" r)) *hvac-sl-len*)
        dp-l (* *hvac-sl-zeta* (cdr (assoc "PD" r)))
        dp-tot (/ (+ dp-f dp-l) 1000.0))
  (setq *hvac-sl-res*
    (list (cons "KW" *hvac-sl-kw*) (cons "FLOW" *hvac-sl-flow*) (cons "DN" (cdr (assoc "DN" r)))
          (cons "V" (cdr (assoc "V" r))) (cons "RM" (cdr (assoc "RM" r)))
          (cons "DPT" dp-tot) (cons "INS" (cdr (assoc "INSUL" r)))))
  (set_tile "sl_out1" (strcat "选定 DN" (itoa (cdr (assoc "DN" r)))
                              " (内径 " (hvac:num-str (cdr (assoc "DI" r)) 1) "mm)"
                              " | 流速 v=" (hvac:num-str (cdr (assoc "V" r)) 2)
                              " m/s (限值 " (hvac:num-str (cdr (assoc "VMAX" r)) 1) ")"))
  (set_tile "sl_out2" (strcat "比摩阻 Rm=" (hvac:num-str (cdr (assoc "RM" r)) 1)
                              " Pa/m | 管段总压降=" (hvac:num-str dp-tot 2)
                              " kPa | 建议橡塑保温 " (itoa (cdr (assoc "INSUL" r))) "mm"))
)

(defun c:SLJS (/ dcl-id res pt out-rows kw dt flow r)
  (hvac:init-defaults)
  (setq *hvac-sl-kw* 100.0 *hvac-sl-dt* 5.0 *hvac-sl-flow* 17.2
        *hvac-sl-mat* "STEEL" *hvac-sl-temp* 10.0 *hvac-sl-dn* *hvac-pipe-dn*
        *hvac-sl-len* 30.0 *hvac-sl-zeta* 5.0 *hvac-sl-res* nil)
  (setq dcl-id (hvac:open-dialog "hvac_calc_pipe"))
  (if dcl-id
    (progn
      (set_tile "sl_kw" "100")
      (set_tile "sl_dt" "5")
      (set_tile "sl_flow" "17.20")
      (set_tile "sl_steel" "1")
      (set_tile "sl_cold" "1")
      (set_tile "sl_dn" (itoa *hvac-sl-dn*))
      (set_tile "sl_len" "30")
      (set_tile "sl_zeta" "5")
      (hvac:sljs-update T)
      (action_tile "btn_auto"  "(hvac:sljs-update T)")
      (action_tile "btn_check" "(hvac:sljs-update nil)")
      (action_tile "btn_apply" "(hvac:sljs-update nil) (done_dialog 2)")
      (action_tile "btn_table" "(hvac:sljs-update nil) (done_dialog 3)")
      (action_tile "cancel"    "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (cond
        ((= res 2)
         (setq *hvac-pipe-dn* *hvac-sl-dn*)
         (princ (strcat "\n[SLJS] 已将管径 DN" (itoa *hvac-sl-dn*) " 应用到 SG 绘图默认参数。"))
        )
        ((and (= res 3) *hvac-sl-res*)
         (hvac:begin-cmd)
         (setq pt (getpoint "\n指定水管水力计算表插入点: "))
         (if pt
           (progn
             (setq out-rows
               (list
                 (list (strcat "DN" (itoa (cdr (assoc "DN" *hvac-sl-res*))))
                       (hvac:num-str (cdr (assoc "KW" *hvac-sl-res*)) 1)
                       (hvac:num-str (cdr (assoc "FLOW" *hvac-sl-res*)) 2)
                       (hvac:num-str (cdr (assoc "V" *hvac-sl-res*)) 2)
                       (hvac:num-str (cdr (assoc "RM" *hvac-sl-res*)) 1)
                       (hvac:num-str (cdr (assoc "DPT" *hvac-sl-res*)) 2)
                       (strcat (itoa (cdr (assoc "INS" *hvac-sl-res*))) "mm"))
               )
             )
             (hvac:draw-table pt "水管水力计算表"
               '("公称管径" "负荷kW" "流量m3/h" "流速m/s" "比摩阻Pa/m" "总压降kPa" "保温厚")
               '(20 18 20 18 22 20 18) out-rows "H-TABLE")
             (princ "\n[SLJS] 水管水力计算表已生成。")
           )
         )
         (hvac:end-cmd)
        )
      )
    )
    (progn
      (setq kw (cond ((getreal "\n输入冷/热负荷(kW) <100>: ")) (100.0)))
      (setq dt (cond ((getreal "\n输入供回水温差(℃, 空调水5/采暖10或25) <5>: ")) (5.0)))
      (setq flow (hvac:load-to-flow kw dt))
      (setq r (hvac:auto-size-pipe flow "STEEL" 10.0 300.0))
      (princ (strcat "\n[SLJS] 流量=" (hvac:num-str flow 2) "m3/h -> 推荐 DN"
                     (itoa (cdr (assoc "DN" r))) " | v="
                     (hvac:num-str (cdr (assoc "V" r)) 2) "m/s | Rm="
                     (hvac:num-str (cdr (assoc "RM" r)) 1) "Pa/m"))
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 31: FHJS - 房间冷热负荷、新风量与换气次数快速估算器 (支持拾取图面房间面积)
;; ----------------------------------------------------------------------------

(defun hvac:fhjs-update (/ idx area height row rname qc-idx qh-idx dens fa-p ach people
                           qc-kw qh-kw fa-m3h ex-m3h fcu fcu-cnt)
  (setq idx (atoi (get_tile "fh_type"))
        area (max 1.0 (atof (get_tile "fh_area")))
        height (max 2.0 (atof (get_tile "fh_h"))))
  (setq row (nth idx *hvac-room-loads*))
  (setq rname (nth 0 row) qc-idx (nth 1 row) qh-idx (nth 2 row)
        dens (nth 3 row) fa-p (nth 4 row) ach (nth 5 row))
  (setq qc-kw (/ (* area qc-idx) 1000.0)
        qh-kw (/ (* area qh-idx) 1000.0))
  (setq people (max 1.0 (/ area dens)))
  (setq fa-m3h (* people fa-p))
  (setq ex-m3h (* area height ach))
  (if (> qc-kw 0.0)
    (progn
      (setq fcu-cnt (max 1 (hvac:ceil (/ qc-kw 7.0))))
      (setq fcu (hvac:select-fcu (/ qc-kw (float fcu-cnt))))
    )
    (setq fcu nil fcu-cnt 0)
  )
  (setq *hvac-fh-res*
    (list (cons "NAME" rname) (cons "AREA" area) (cons "QC" qc-kw) (cons "QH" qh-kw)
          (cons "FA" fa-m3h) (cons "EX" ex-m3h) (cons "ACH" ach)
          (cons "FCU" (if fcu (strcat (itoa fcu-cnt) "x" (car fcu)) ""))))
  (set_tile "fh_out1" (strcat "冷负荷=" (hvac:num-str qc-kw 2) "kW (" (itoa (fix qc-idx))
                              "W/m2) | 热负荷=" (hvac:num-str qh-kw 2) "kW (" (itoa (fix qh-idx)) "W/m2)"))
  (set_tile "fh_out2" (if (> ex-m3h 0.0)
                        (strcat "机械排风(" (itoa (fix ach)) "次/h)=" (itoa (hvac:round ex-m3h))
                                " m3/h | 补风建议=" (itoa (hvac:round (* 0.85 ex-m3h))) " m3/h")
                        (strcat "新风量=" (itoa (hvac:round fa-m3h)) " m3/h | 推荐末端: "
                                (if fcu (strcat (itoa fcu-cnt) "台 " (car fcu)) "无"))))
)

(defun c:FHJS (/ dcl-id res area height pick pt lbl ex-m3h)
  (hvac:init-defaults)
  (setq area 50.0 height 3.5 *hvac-fh-res* nil)
  (setq pick (entsel "\n请点选闭合房间多段线自动读取面积，或直接回车手动输入: "))
  (if (and pick (= (cdr (assoc 0 (entget (car pick)))) "LWPOLYLINE"))
    (progn
      (setq area (/ (hvac:ent-area (car pick)) 1000000.0))
      (if (< area 0.5) (setq area 50.0))
      (princ (strcat "\n已自动提取房间面积: " (hvac:num-str area 2) " m2"))
    )
  )
  (setq dcl-id (hvac:open-dialog "hvac_calc_load"))
  (if dcl-id
    (progn
      (hvac:populate-list "fh_type" (mapcar 'car *hvac-room-loads*))
      (set_tile "fh_type" "0")
      (set_tile "fh_area" (hvac:num-str area 2))
      (set_tile "fh_h" (hvac:num-str height 1))
      (hvac:fhjs-update)
      (action_tile "fh_type"   "(hvac:fhjs-update)")
      (action_tile "btn_calc"  "(hvac:fhjs-update)")
      (action_tile "btn_stamp" "(hvac:fhjs-update) (done_dialog 2)")
      (action_tile "cancel"    "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (if (and (= res 2) *hvac-fh-res*)
        (progn
          (hvac:begin-cmd)
          (setq pt (getpoint "\n指定房间负荷标注插入点: "))
          (if pt
            (progn
              (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
              (setq ex-m3h (cdr (assoc "EX" *hvac-fh-res*)))
              (setq lbl
                (if (> ex-m3h 0.0)
                  (strcat (cdr (assoc "NAME" *hvac-fh-res*)) " A=" (hvac:num-str (cdr (assoc "AREA" *hvac-fh-res*)) 1)
                          "m2\\P排风=" (itoa (hvac:round ex-m3h))
                          "m3/h (" (itoa (fix (cdr (assoc "ACH" *hvac-fh-res*)))) "次/h)\\P补风="
                          (itoa (hvac:round (* 0.85 ex-m3h))) "m3/h")
                  (strcat (cdr (assoc "NAME" *hvac-fh-res*)) " A=" (hvac:num-str (cdr (assoc "AREA" *hvac-fh-res*)) 1)
                          "m2\\PQc=" (hvac:num-str (cdr (assoc "QC" *hvac-fh-res*)) 1)
                          "kW  Qh=" (hvac:num-str (cdr (assoc "QH" *hvac-fh-res*)) 1)
                          "kW\\P新风=" (itoa (hvac:round (cdr (assoc "FA" *hvac-fh-res*))))
                          "m3/h " (cdr (assoc "FCU" *hvac-fh-res*)))
                )
              )
              (hvac:make-mtext (hvac:3d0 pt) lbl (* 0.85 (hvac:th)) (* 36.0 (hvac:th)) "H-ANNO" 5 nil)
              (princ "\n[FHJS] 房间负荷信息已标注至图面。")
            )
          )
          (hvac:end-cmd)
        )
      )
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 32: HXJS - 湿空气焓湿图状态点与空调处理过程计算器
;; ----------------------------------------------------------------------------

(defun hvac:hxjs-update (/ t1 rh1 t2 rh2 patm q-air r1 r2 m-air q-tot w-cond)
  (setq t1    (atof (get_tile "hx_t1"))
        rh1   (atof (get_tile "hx_rh1"))
        t2    (atof (get_tile "hx_t2"))
        rh2   (atof (get_tile "hx_rh2"))
        patm  (atof (get_tile "hx_p"))
        q-air (max 10.0 (atof (get_tile "hx_q"))))
  (setq r1 (hvac:calc-psychrometrics t1 rh1 patm))
  (setq r2 (hvac:calc-psychrometrics t2 rh2 patm))
  (setq m-air (/ (* q-air (cdr (assoc "RHO" r1))) 3600.0))
  (setq q-tot (* m-air (- (cdr (assoc "H" r1)) (cdr (assoc "H" r2)))))
  (setq w-cond (* m-air (- (cdr (assoc "D" r1)) (cdr (assoc "D" r2))) 3.6))
  (setq *hvac-hx-res*
    (list (cons "T1" t1) (cons "RH1" rh1) (cons "T2" t2) (cons "RH2" rh2)
          (cons "Q" q-air) (cons "QTOT" q-tot) (cons "R1" r1) (cons "R2" r2)))
  (set_tile "hx_out1"
    (strcat "初态1: d=" (hvac:num-str (cdr (assoc "D" r1)) 2) "g/kg | h="
            (hvac:num-str (cdr (assoc "H" r1)) 2) "kJ/kg | tw="
            (hvac:num-str (cdr (assoc "TW" r1)) 1) "℃ | td="
            (hvac:num-str (cdr (assoc "TD" r1)) 1) "℃"))
  (set_tile "hx_out2"
    (strcat "终态2: d=" (hvac:num-str (cdr (assoc "D" r2)) 2) "g/kg | h="
            (hvac:num-str (cdr (assoc "H" r2)) 2) "kJ/kg | tw="
            (hvac:num-str (cdr (assoc "TW" r2)) 1) "℃ | td="
            (hvac:num-str (cdr (assoc "TD" r2)) 1) "℃"))
  (set_tile "hx_out3"
    (strcat "处理冷/热量 Q=" (hvac:num-str q-tot 2) " kW | 析湿/加湿量="
            (hvac:num-str w-cond 2) " kg/h | 密度=" (hvac:num-str (cdr (assoc "RHO" r1)) 3) " kg/m3"))
)

(defun c:HXJS (/ dcl-id res pt r1 r2 out-rows)
  (hvac:init-defaults)
  (setq *hvac-hx-res* nil)
  (setq dcl-id (hvac:open-dialog "hvac_calc_psychro"))
  (if dcl-id
    (progn
      (set_tile "hx_t1" "33.5") (set_tile "hx_rh1" "65")
      (set_tile "hx_t2" "14.0") (set_tile "hx_rh2" "90")
      (set_tile "hx_p" "101.325") (set_tile "hx_q" "10000")
      (hvac:hxjs-update)
      (action_tile "btn_calc"  "(hvac:hxjs-update)")
      (action_tile "btn_table" "(hvac:hxjs-update) (done_dialog 2)")
      (action_tile "cancel"    "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (if (and (= res 2) *hvac-hx-res*)
        (progn
          (hvac:begin-cmd)
          (setq pt (getpoint "\n指定焓湿计算表插入点: "))
          (if pt
            (progn
              (setq r1 (cdr (assoc "R1" *hvac-hx-res*))
                    r2 (cdr (assoc "R2" *hvac-hx-res*)))
              (setq out-rows
                (list
                  (list "初态(处理前)" (hvac:num-str (cdr (assoc "T1" *hvac-hx-res*)) 1)
                        (hvac:num-str (cdr (assoc "RH1" *hvac-hx-res*)) 1)
                        (hvac:num-str (cdr (assoc "D" r1)) 2) (hvac:num-str (cdr (assoc "H" r1)) 2)
                        (hvac:num-str (cdr (assoc "TW" r1)) 1) (hvac:num-str (cdr (assoc "TD" r1)) 1))
                  (list "终态(处理后)" (hvac:num-str (cdr (assoc "T2" *hvac-hx-res*)) 1)
                        (hvac:num-str (cdr (assoc "RH2" *hvac-hx-res*)) 1)
                        (hvac:num-str (cdr (assoc "D" r2)) 2) (hvac:num-str (cdr (assoc "H" r2)) 2)
                        (hvac:num-str (cdr (assoc "TW" r2)) 1) (hvac:num-str (cdr (assoc "TD" r2)) 1))
                )
              )
              (hvac:draw-table pt (strcat "空气处理过程计算表 (风量" (itoa (fix (cdr (assoc "Q" *hvac-hx-res*))))
                                          "m3/h, Q=" (hvac:num-str (cdr (assoc "QTOT" *hvac-hx-res*)) 1) "kW)")
                '("状态点" "干球℃" "湿度%" "含湿g/kg" "比焓kJ/kg" "湿球℃" "露点℃")
                '(24 16 16 20 20 16 16) out-rows "H-TABLE")
              (princ "\n[HXJS] 空气处理过程计算表已生成。")
            )
          )
          (hvac:end-cmd)
        )
      )
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 33: SBJS - 水泵/风机功率与闭式膨胀水箱选型计算器
;; ----------------------------------------------------------------------------

(defun c:SBJS (/ mode q h eff p-shaft p-motor vol dt-max p1 p2 v-exp v-tank pt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Pump Fan Tank")
  (setq mode (getkword "\n选择设备计算项 [水泵功率(Pump)/风机功率(Fan)/膨胀水箱(Tank)] <Pump>: "))
  (if (null mode) (setq mode "Pump"))
  (cond
    ((= mode "Pump")
     (setq q (cond ((getreal "\n水泵设计流量 G(m3/h) <50>: ")) (50.0)))
     (setq h (cond ((getreal "\n水泵设计扬程 H(m) <32>: ")) (32.0)))
     (setq eff (cond ((getreal "\n水泵效率 (0.55~0.80) <0.72>: ")) (0.72)))
     (setq p-shaft (/ (* 9.81 q h) (* 3600.0 (max 0.2 eff))))
     (setq p-motor (* 1.15 p-shaft))
     (princ (strcat "\n[SBJS-水泵] 流量=" (hvac:num-str q 1) "m3/h 扬程=" (hvac:num-str h 1)
                    "m -> 轴功率=" (hvac:num-str p-shaft 2) "kW, 配电机功率>=" (hvac:num-str p-motor 2) "kW"))
     (if (setq pt (getpoint "\n点选插入水泵选型表位置 [回车跳过]: "))
       (hvac:draw-table pt "空调循环水泵选型计算表"
         '("流量(m3/h)" "扬程(m)" "效率" "轴功率(kW)" "建议电机(kW)")
         '(22 18 16 22 24)
         (list (list (hvac:num-str q 1) (hvac:num-str h 1) (hvac:num-str eff 2)
                     (hvac:num-str p-shaft 2) (hvac:num-str p-motor 2)))
         "H-TABLE")
     )
    )
    ((= mode "Fan")
     (setq q (cond ((getreal "\n风机设计风量 L(m3/h) <15000>: ")) (15000.0)))
     (setq h (cond ((getreal "\n风机设计全压 P(Pa) <600>: ")) (600.0)))
     (setq eff (cond ((getreal "\n风机全压效率 (0.55~0.75) <0.65>: ")) (0.65)))
     (setq p-shaft (/ (* q h) (* 3600000.0 (max 0.2 eff))))
     (setq p-motor (* 1.15 p-shaft))
     (princ (strcat "\n[SBJS-风机] 风量=" (itoa (fix q)) "m3/h 全压=" (itoa (fix h))
                    "Pa -> 轴功率=" (hvac:num-str p-shaft 2) "kW, 配电机功率>=" (hvac:num-str p-motor 2) "kW"))
     (if (setq pt (getpoint "\n点选插入风机选型表位置 [回车跳过]: "))
       (hvac:draw-table pt "通风机选型计算表"
         '("风量(m3/h)" "全压(Pa)" "效率" "轴功率(kW)" "建议电机(kW)")
         '(22 18 16 22 24)
         (list (list (itoa (fix q)) (itoa (fix h)) (hvac:num-str eff 2)
                     (hvac:num-str p-shaft 2) (hvac:num-str p-motor 2)))
         "H-TABLE")
     )
    )
    ((= mode "Tank")
     (setq vol (cond ((getreal "\n空调水系统总水容量 Vc(L, 约1.0~1.5 L/m2建筑面积) <5000>: ")) (5000.0)))
     (setq dt-max (cond ((getreal "\n水系统最大温差 dT(℃, 两管制冬夏取55, 单冷取25) <55>: ")) (55.0)))
     (setq p1 (cond ((getreal "\n系统静压 P1(MPa绝对压力, 如0.35) <0.35>: ")) (0.35)))
     (setq p2 (cond ((getreal "\n最高工作压力 P2(MPa绝对压力, 如0.55) <0.55>: ")) (0.55)))
     (setq v-exp (* 0.0005 dt-max vol))
     (setq v-tank (* 1.25 (/ v-exp (max 0.1 (- 1.0 (/ p1 (max (+ p1 0.05) p2)))))))
     (princ (strcat "\n[SBJS-膨胀罐] 膨胀水量 Ve=" (hvac:num-str v-exp 1)
                    "L -> 闭式膨胀罐总容积>=" (hvac:num-str v-tank 0) "L"))
    )
  )
  (hvac:end-cmd)
)

(princ)
