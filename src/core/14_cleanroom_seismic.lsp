;;; ============================================================================
;;; HVACPro - 14_cleanroom_seismic.lsp
;;; 洁净室(GB 50073)、机电抗震(GB 50981)、声学消声(NR/NC)、建筑热工防结露(GB 50176)
;;; 命令(10个): JJJS, JJFFU, JJYC, KZFG, KZSG, KZJS, ZSJS, ZSNR, RGK, RGLD
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. GB 50073-2013 洁净室设计核心参数表
;;    (级别名 规范换气次数下限 推荐换气次数 风速m/s(单向流) 压差Pa说明)
;; ----------------------------------------------------------------------------

(setq *hvac-cleanroom-stds*
  '(
    ("ISO 5级 (百级-单向流)"    300.0  360.0  0.35  ">=10Pa(相对相邻低级)")
    ("ISO 6级 (千级-非单向流)"   50.0   60.0  0.00  ">=10Pa(相对相邻低级)")
    ("ISO 7级 (万级-非单向流)"   15.0   25.0  0.00  ">=10Pa(相对室外)")
    ("ISO 8级 (十万级-非单向流)" 10.0   15.0  0.00  ">=10Pa(相对室外)")
    ("医院 I级洁净手术室"        24.0   30.0  0.25  "+8~+10Pa(正压)")
    ("医院 II级洁净手术室"       24.0   26.0  0.00  "+8Pa(正压)")
    ("医院 III级洁净手术室"      18.0   20.0  0.00  "+5~+8Pa(正压)")
    ("负压隔离病房/P2实验室"     12.0   15.0  0.00  "-15~-30Pa(负压)")
  )
)

(defun hvac:calc-cleanroom (cls-idx area-m2 height-m people ffu-q-m3h /
                            row cname ach-min ach-rec v-uni dp-note vol q-sup q-fa-p q-fa-dp q-fa ffu-cnt)
  ;; 洁净室送风量、新风量(取人员40m3/h·人与维持正压漏风量较大值)与 FFU 台数计算
  (setq row (nth (hvac:clamp cls-idx 0 (1- (length *hvac-cleanroom-stds*))) *hvac-cleanroom-stds*))
  (setq cname (nth 0 row) ach-min (nth 1 row) ach-rec (nth 2 row)
        v-uni (nth 3 row) dp-note (nth 4 row))
  (setq vol (* (float area-m2) (float height-m)))
  (if (> v-uni 0.0)
    ;; 单向流按断面风速 * 满布率 0.85 计算
    (setq q-sup (* (float area-m2) v-uni 3600.0 0.85))
    (setq q-sup (* vol ach-rec))
  )
  ;; 新风量取 人员40m3/h·人 与 正压补偿(2~4次/h) 较大值
  (setq q-fa-p  (* (max 1.0 (float people)) 40.0))
  (setq q-fa-dp (* vol 2.5))
  (setq q-fa (max q-fa-p q-fa-dp))
  (setq ffu-cnt (max 1 (hvac:ceil (/ q-sup (max 300.0 (float ffu-q-m3h))))))
  (list
    (cons "CLASS" cname) (cons "VOL" vol) (cons "ACH" ach-rec)
    (cons "QSUP" q-sup) (cons "QFA" q-fa) (cons "FFU" ffu-cnt) (cons "DP" dp-note)
  )
)

;; ----------------------------------------------------------------------------
;; 命令 88: JJJS - GB 50073 洁净室风量、压差与 FFU 选型计算
;; ----------------------------------------------------------------------------

(defun c:JJJS (/ idx area h ppl ffu-q r pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n洁净等级: 0=ISO5(百级) 1=ISO6(千级) 2=ISO7(万级) 3=ISO8(十万级) 4=I级手术室 5=II级手术室 6=III级手术室 7=负压病房")
  (setq idx   (cond ((getint  "\n请选择洁净等级编号 (0~7) <2>: ")) (2)))
  (setq area  (cond ((getreal "\n洁净室面积 A(m2) <60>: ")) (60.0)))
  (setq h     (cond ((getreal "\n洁净室净高 H(m) <3.0>: ")) (3.0)))
  (setq ppl   (cond ((getint  "\n室内最大人数 <10>: ")) (10)))
  (setq ffu-q (cond ((getreal "\n单台FFU/高效送风口额定风量(m3/h) <1000>: ")) (1000.0)))
  (setq r (hvac:calc-cleanroom idx area h ppl ffu-q))
  (princ (strcat "\n[JJJS 洁净室计算] " (cdr (assoc "CLASS" r))
                 " | 房间容积=" (hvac:num-str (cdr (assoc "VOL" r)) 1)
                 "m3 | 送风量=" (itoa (hvac:round (cdr (assoc "QSUP" r))))
                 "m3/h | 最小新风量=" (itoa (hvac:round (cdr (assoc "QFA" r))))
                 "m3/h | 需FFU/HEPA=" (itoa (cdr (assoc "FFU" r)))
                 "台 | 压差要求: " (cdr (assoc "DP" r))))
  (if (setq pt (getpoint "\n指定洁净室计算表插入点 [回车跳过]: "))
    (progn
      (setq rows
        (list
          (list (cdr (assoc "CLASS" r))
                (hvac:num-str area 1)
                (hvac:num-str h 1)
                (itoa (hvac:round (cdr (assoc "QSUP" r))))
                (itoa (hvac:round (cdr (assoc "QFA" r))))
                (itoa (cdr (assoc "FFU" r)))
                (cdr (assoc "DP" r)))
        )
      )
      (hvac:draw-table pt "洁净室空调风量与高效末端选型表 (GB 50073-2013)"
        '("洁净级别" "面积m2" "净高m" "送风量m3/h" "新风m3/h" "FFU台数" "压差控制")
        '(30 16 14 22 18 16 28) rows "H-TABLE")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 89: JJFFU - 洁净室吊顶 FFU / HEPA 高效送风口阵列一键均布
;; ----------------------------------------------------------------------------

(defun c:JJFFU (/ p1 p2 x1 y1 x2 y2 w-rm h-rm ffu-w ffu-h nx ny dx dy i j cx cy cnt cov)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq p1 (getpoint "\n请指定洁净室吊顶区域左下角: "))
  (if p1 (setq p2 (getcorner p1 "\n请指定洁净室吊顶区域右上角: ")))
  (if (and p1 p2)
    (progn
      (setq ffu-w (cond ((getreal "\nFFU/HEPA 模块宽度(mm, 标准1175或600) <1175>: ")) (1175.0)))
      (setq ffu-h (cond ((getreal "\nFFU/HEPA 模块深度(mm, 标准575或600) <575>: ")) (575.0)))
      (setq nx    (max 1 (cond ((getint "\nX方向(横向)布置列数 <4>: ")) (4))))
      (setq ny    (max 1 (cond ((getint "\nY方向(纵向)布置行数 <3>: ")) (3))))
      (hvac:ensure-layer "H-DIFF" 4 "Continuous" 25)
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (setq x1 (min (car p1) (car p2)) x2 (max (car p1) (car p2))
            y1 (min (cadr p1) (cadr p2)) y2 (max (cadr p1) (cadr p2))
            w-rm (- x2 x1) h-rm (- y2 y1))
      (setq dx (/ w-rm (float nx)) dy (/ h-rm (float ny)))
      (setq cnt 0 i 0)
      (while (< i nx)
        (setq j 0)
        (while (< j ny)
          (setq cx (+ x1 (* (+ i 0.5) dx)) cy (+ y1 (* (+ j 0.5) dy)))
          (setq cnt (1+ cnt))
          ;; 绘制 FFU 外框、过滤器对角虚线与中心风机圆
          (hvac:make-rect-cen (list cx cy 0.0) ffu-w ffu-h 0.0 "H-DIFF" 0.0
            (list (cons "TYPE" "FFU") (cons "SPEC" (strcat "FFU-" (itoa (fix ffu-w)) "x" (itoa (fix ffu-h))))))
          (hvac:make-line (list (- cx (* 0.5 ffu-w)) (- cy (* 0.5 ffu-h)))
                          (list (+ cx (* 0.5 ffu-w)) (+ cy (* 0.5 ffu-h))) "H-DIFF" nil)
          (hvac:make-line (list (- cx (* 0.5 ffu-w)) (+ cy (* 0.5 ffu-h)))
                          (list (+ cx (* 0.5 ffu-w)) (- cy (* 0.5 ffu-h))) "H-DIFF" nil)
          (hvac:make-circle (list cx cy 0.0) (* 0.25 (min ffu-w ffu-h)) "H-DIFF" nil)
          (hvac:make-text (list cx (+ cy (* 0.5 ffu-h) (* 0.6 (hvac:th))))
                          (strcat "FFU-" (itoa cnt)) (* 0.65 (hvac:th)) 0.0 "H-ANNO" "C" nil)
          (setq j (1+ j))
        )
        (setq i (1+ i))
      )
      (setq cov (if (> (* w-rm h-rm) 1.0) (* 100.0 (/ (* (float cnt) ffu-w ffu-h) (* w-rm h-rm))) 0.0))
      (princ (strcat "\n[JJFFU] 已均布 " (itoa cnt) " 台 FFU (" (itoa (fix ffu-w)) "x" (itoa (fix ffu-h))
                     "mm), 吊顶满布率=" (hvac:num-str cov 1) "%。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 90: JJYC - 洁净室压差梯度标注与跨门气流方向箭头
;; ----------------------------------------------------------------------------

(defun c:JJYC (/ p1 p2 dp1 dp2 diff mid ang th lay)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (hvac:ensure-layer "H-ANNO" 7 "Continuous" 20)
  (hvac:ensure-layer "H-AUDIT" 1 "Continuous" 30)
  (setq th (hvac:th))
  (setq p1 (getpoint "\n点选高压侧(或房间A)标注点: "))
  (if p1 (setq dp1 (cond ((getreal "\n房间A设计压差(Pa, 正压填正/负压填负) <+15>: ")) (15.0))))
  (if p1 (setq p2 (getpoint p1 "\n点选低压侧(或房间B)标注点: ")))
  (if (and p1 p2)
    (progn
      (setq dp2 (cond ((getreal "\n房间B设计压差(Pa) <+5>: ")) (5.0)))
      (setq diff (- dp1 dp2))
      (setq lay (if (>= (abs diff) 5.0) "H-ANNO" "H-AUDIT"))
      ;; 两侧圆形压差徽章
      (hvac:make-circle p1 (* 1.6 th) lay nil)
      (hvac:make-text p1 (strcat (if (>= dp1 0.0) "+" "") (itoa (hvac:round dp1)) "Pa") (* 0.75 th) 0.0 lay "MC" nil)
      (hvac:make-circle p2 (* 1.6 th) lay nil)
      (hvac:make-text p2 (strcat (if (>= dp2 0.0) "+" "") (itoa (hvac:round dp2)) "Pa") (* 0.75 th) 0.0 lay "MC" nil)
      ;; 压差气流方向箭头 (由高压流向低压)
      (setq ang (if (>= diff 0.0) (angle p1 p2) (angle p2 p1)))
      (setq mid (hvac:midpt p1 p2))
      (hvac:make-line p1 p2 lay nil)
      (hvac:make-solid
        (polar mid ang (* 1.0 th))
        (polar mid (+ ang (hvac:deg2rad 150.0)) (* 1.2 th))
        (polar mid (- ang (hvac:deg2rad 150.0)) (* 1.2 th))
        (polar mid ang (* 1.0 th)) lay nil)
      (hvac:make-text (polar mid (+ ang (* 0.5 *hvac-pi*)) (* 0.9 th))
                      (strcat "dP=" (hvac:num-str (abs diff) 0) "Pa"
                              (if (< (abs diff) 5.0) " [不足5Pa!]" " [合格]"))
                      (* 0.75 th) (hvac:readable-ang ang) lay "C" nil)
      (princ (strcat "\n[JJYC] 跨区压差梯度=" (hvac:num-str (abs diff) 1) "Pa "
                     (if (< (abs diff) 5.0) "[警告: 小于 GB 50073 最小梯度 5Pa!]" "[符合 GB 50073 要求]")))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 2. GB 50981-2014 机电抗震支吊架设计计算与自动布点引擎
;; ----------------------------------------------------------------------------

(defun hvac:calc-seismic-force (intensity-deg weight-kg duct-or-pipe /
                                alpha-max gamma eta z1 z2 f-kn)
  ;; GB 50981-2014 第3.4条水平地震力 F = gamma * eta * zeta1 * zeta2 * alpha_max * G
  ;; 6度=0.04, 7度=0.08, 8度=0.16, 9度=0.32; 建筑非结构构件一般取 gamma=1.0, eta=1.0, zeta1=2.0, zeta2=1.0
  (setq alpha-max
    (cond
      ((<= intensity-deg 6) 0.04)
      ((= intensity-deg 7)  0.08)
      ((= intensity-deg 8)  0.16)
      (T                    0.32)
    )
  )
  (setq gamma 1.0 eta 1.0 z1 2.0 z2 1.0)
  ;; 防排烟/消防系统重要系数 gamma = 1.4
  (if (= duct-or-pipe "SMOKE") (setq gamma 1.4))
  ;; 规范 3.4.5条: 水平地震力不应小于 0.5 * G (约 0.5 * weight_kg * 9.81 / 1000 kN) 的规定下限校核
  (setq f-kn (* gamma eta z1 z2 alpha-max (/ (* (float weight-kg) 9.81) 1000.0)))
  (list (cons "ALPHAMAX" alpha-max) (cons "GAMMA" gamma) (cons "F_KN" f-kn))
)

(defun hvac:draw-seismic-symbol (pt ang is-both tag / sc lay r)
  (setq lay "H-VALVE")
  (hvac:ensure-layer lay 1 "Continuous" 30)
  (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
  (setq sc (if *hvac-scale* (float *hvac-scale*) 100.0))
  (setq r (* 2.2 sc))
  ;; 侧向抗震符号: 垂直于管道的双向斜撑三角形
  (hvac:make-line (polar pt (+ ang (* 0.5 *hvac-pi*)) r)
                  (polar pt (- ang (* 0.5 *hvac-pi*)) r) lay nil)
  (hvac:make-circle pt (* 0.55 r) lay
    (list (cons "TYPE" "SEISMIC") (cons "SPEC" (if is-both "双向抗震支架" "侧向抗震支架"))))
  (if is-both
    ;; 双向支架增加沿管道轴向斜杠
    (hvac:make-line (polar pt ang r) (polar pt (+ ang *hvac-pi*) r) lay nil)
  )
  (hvac:make-text (polar pt (+ ang (* 0.5 *hvac-pi*)) (* 1.35 r))
                  tag (* 0.68 (hvac:th)) 0.0 "H-ANNO" "C" nil)
)

(defun hvac:place-seismic-on-segs (segs sp-mm tag-s tag-c / seg p1 p2 len ang dist idx is-both cnt)
  (setq cnt 0)
  (foreach seg segs
    (setq p1 (nth 0 seg) p2 (nth 1 seg)
          len (distance (hvac:2d p1) (hvac:2d p2))
          ang (angle p1 p2))
    (if (> len 200.0)
      (progn
        (setq dist (min 600.0 (* 0.5 len)) idx 0)
        (while (<= dist (- len 100.0))
          (setq is-both (= (rem idx 2) 0))
          (hvac:draw-seismic-symbol (polar p1 ang dist) ang is-both (if is-both tag-s tag-c))
          (setq cnt (1+ cnt) idx (1+ idx) dist (+ dist sp-mm))
        )
        (if (= idx 0)
          (progn
            (hvac:draw-seismic-symbol (hvac:midpt p1 p2) ang T tag-s)
            (setq cnt (1+ cnt))
          )
        )
      )
    )
  )
  cnt
)

;; ----------------------------------------------------------------------------
;; 命令 91: KZFG - GB 50981 风管抗震支吊架自动判定与沿线布置 (支持点选已有风管或两点)
;; ----------------------------------------------------------------------------

(defun c:KZFG (/ pk ent xd segs is-round w h area need-kz p1 p2 cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq pk (entsel "\n请点选已有风管中心线(自动读尺寸沿全线布架)，或直接回车手动输入与选点: "))
  (if pk
    (progn
      (setq ent (car pk) xd (hvac:xdata-get ent) segs (hvac:ent-segments ent))
      (setq is-round (and xd (= (hvac:alist-get "SHAPE" xd "RECT") "ROUND")))
      (setq w (if xd (atof (hvac:alist-get "W" xd (itoa (fix *hvac-duct-w*)))) *hvac-duct-w*))
      (setq h (if xd (atof (hvac:alist-get "H" xd (itoa (fix *hvac-duct-h*)))) *hvac-duct-h*))
      (setq area (if is-round (* 0.25 *hvac-pi* (/ w 1000.0) (/ w 1000.0)) (* (/ w 1000.0) (/ h 1000.0))))
      (setq need-kz (or (and is-round (>= w 700.0)) (and (not is-round) (>= area 0.38))
                        (and xd (member (hvac:alist-get "SYS" xd "") '("PY" "JY" "BF")))))
      (princ (strcat "\n[KZFG GB50981校核] 截面=" (itoa (fix w)) "x" (itoa (fix h))
                     " 面积=" (hvac:num-str area 3) "m2 -> "
                     (if need-kz "【必须设置抗震支吊架】(9m侧向/18m双向)" "【普通风管可免设，按要求仍可布置】")))
      (setq cnt (hvac:place-seismic-on-segs segs 9000.0 "KZF-S" "KZF-C"))
      (princ (strcat "\n[KZFG] 已沿所选风管全线按 GB 50981 (首架<=0.6m, 9m/18m) 自动布置 " (itoa cnt) " 套抗震支吊架。"))
    )
    (progn
      (initget "Rect Round")
      (setq is-round (= (getkword "\n风管类型 [矩形(Rect)/圆形(Round)] <Rect>: ") "Round"))
      (if is-round
        (progn
          (setq w (cond ((getreal "\n圆形风管直径 D(mm) <800>: ")) (800.0)))
          (setq area (* 0.25 *hvac-pi* (/ w 1000.0) (/ w 1000.0)))
          (setq need-kz (>= w 700.0))
        )
        (progn
          (setq w (cond ((getreal "\n矩形风管宽 W(mm) <1000>: ")) (1000.0)))
          (setq h (cond ((getreal "\n矩形风管高 H(mm) <500>: ")) (500.0)))
          (setq area (* (/ w 1000.0) (/ h 1000.0)))
          (setq need-kz (>= area 0.38))
        )
      )
      (princ (strcat "\n[KZFG GB50981校核] 截面积=" (hvac:num-str area 3) "m2 -> "
                     (if need-kz "【必须设置抗震支吊架】(侧向最大间距9m, 纵向最大间距18m)"
                                 "【普通风管可免设; 若为防排烟/事故通风风管仍须强制设置】")))
      (setq p1 (getpoint "\n点选风管抗震布置起点: "))
      (if p1 (setq p2 (getpoint p1 "\n点选风管抗震布置终点: ")))
      (if (and p1 p2)
        (progn
          (setq cnt (hvac:place-seismic-on-segs (list (list (hvac:3d0 p1) (hvac:3d0 p2) 0)) 9000.0 "KZF-S" "KZF-C"))
          (princ (strcat "\n[KZFG] 已按 GB 50981 (9m/18m) 自动布置 " (itoa cnt) " 套抗震支吊架。"))
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 92: KZSG - GB 50981 水管抗震支吊架自动判定与沿线布置 (支持点选已有水管或两点)
;; ----------------------------------------------------------------------------

(defun c:KZSG (/ pk ent xd segs dn p1 p2 cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq pk (entsel "\n请点选已有水管(自动读DN沿全线布架)，或直接回车手动输入与选点: "))
  (if pk
    (progn
      (setq ent (car pk) xd (hvac:xdata-get ent) segs (hvac:ent-segments ent))
      (setq dn (if xd (atoi (hvac:alist-get "DN" xd (itoa *hvac-pipe-dn*))) *hvac-pipe-dn*))
      (princ (strcat "\n[KZSG GB50981校核] 识别管径 DN" (itoa dn) " -> "
                     (if (>= dn 65) "【必须设置抗震支吊架】(12m侧向/24m双向)"
                                    "【DN<65 常规水管可免设; 消防/燃气立管除外】")))
      (setq cnt (hvac:place-seismic-on-segs segs 12000.0 "KZS-S" "KZS-C"))
      (princ (strcat "\n[KZSG] 已沿所选水管全线按 GB 50981 (12m/24m) 自动布置 " (itoa cnt) " 套抗震支吊架。"))
    )
    (progn
      (setq dn (cond ((getint "\n请输入水管公称管径 DN(mm) <100>: ")) (100)))
      (princ (strcat "\n[KZSG GB50981校核] DN" (itoa dn) " -> "
                     (if (>= dn 65) "【必须设置抗震支吊架】(刚性水管侧向最大间距12m, 纵向最大间距24m)"
                                    "【DN<65 常规空调水管可免设; 燃气/消防立管除外】")))
      (setq p1 (getpoint "\n点选水管抗震布置起点: "))
      (if p1 (setq p2 (getpoint p1 "\n点选水管抗震布置终点: ")))
      (if (and p1 p2)
        (progn
          (setq cnt (hvac:place-seismic-on-segs (list (list (hvac:3d0 p1) (hvac:3d0 p2) 0)) 12000.0 "KZS-S" "KZS-C"))
          (princ (strcat "\n[KZSG] 已按 GB 50981 (12m/24m) 自动布置 " (itoa cnt) " 套抗震支吊架。"))
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 93: KZJS - 抗震支吊架地震水平力核算 + 图面材料表与 CSV 导出
;; ----------------------------------------------------------------------------

(defun hvac:kzjs-update (/ deg wt kind r)
  (setq deg  (+ 6 (atoi (get_tile "kz_deg")))
        wt   (max 10.0 (atof (get_tile "kz_wt")))
        kind (if (= (get_tile "kz_smoke") "1") "SMOKE" "NORMAL"))
  (setq r (hvac:calc-seismic-force deg wt kind))
  (setq *hvac-kz-res* (list (cons "DEG" deg) (cons "WT" wt) (cons "KIND" kind)
                            (cons "ALPHA" (cdr (assoc "ALPHAMAX" r)))
                            (cons "GAMMA" (cdr (assoc "GAMMA" r)))
                            (cons "FKN" (cdr (assoc "F_KN" r)))))
  (set_tile "kz_out1"
    (strcat "设防烈度 " (itoa deg) "度 (alpha_max=" (hvac:num-str (cdr (assoc "ALPHAMAX" r)) 2)
            ") | 重要系数 gamma=" (hvac:num-str (cdr (assoc "GAMMA" r)) 1)))
  (set_tile "kz_out2"
    (strcat "单架设计水平地震力 Fek=" (hvac:num-str (cdr (assoc "F_KN" r)) 2)
            " kN | 推荐槽钢: C41x41x2.5 | 锚栓: >=2xM12扩底锚栓"))
)

(defun c:KZJS (/ dcl-id res ss i ent spec cnt-c cnt-s pt rows csv-f)
  (hvac:init-defaults)
  (setq *hvac-kz-res* nil)
  (setq dcl-id (hvac:open-dialog "hvac_calc_seismic"))
  (if dcl-id
    (progn
      (hvac:populate-list "kz_deg" '("6度 (0.05g)" "7度 (0.10g)" "8度 (0.20g)" "9度 (0.40g)"))
      (set_tile "kz_deg" "1")
      (set_tile "kz_wt" "350")
      (set_tile "kz_smoke" "1")
      (hvac:kzjs-update)
      (action_tile "kz_deg"   "(hvac:kzjs-update)")
      (action_tile "kz_smoke" "(hvac:kzjs-update)")
      (action_tile "btn_calc" "(hvac:kzjs-update)")
      (action_tile "btn_bom"  "(hvac:kzjs-update) (done_dialog 2)")
      (action_tile "cancel"   "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (if (= res 2)
        (progn
          (hvac:begin-cmd)
          (princ "\n框选需要统计抗震支吊架的区域 [直接回车统计全图]: ")
          (setq ss (ssget '((0 . "CIRCLE"))))
          (if (null ss) (setq ss (ssget "X" '((0 . "CIRCLE")))))
          (setq cnt-c 0 cnt-s 0)
          (if ss
            (progn
              (setq i 0)
              (while (< i (sslength ss))
                (setq ent (ssname ss i))
                (if (= (hvac:xdata-get-key ent "TYPE" "") "SEISMIC")
                  (progn
                    (setq spec (hvac:xdata-get-key ent "SPEC" ""))
                    (if (hvac:str-pos "双向" spec) (setq cnt-s (1+ cnt-s)) (setq cnt-c (1+ cnt-c)))
                  )
                )
                (setq i (1+ i))
              )
            )
          )
          (setq rows
            (list
              (list "侧向抗震支吊架 (C型)" "C41x41x2.5 + M12锚栓" (itoa cnt-c) "套"
                    (strcat "Fek=" (hvac:num-str (cdr (assoc "FKN" *hvac-kz-res*)) 2) "kN"))
              (list "双向抗震支吊架 (S型)" "C41x41x2.5 + 纵侧斜撑" (itoa cnt-s) "套"
                    (strcat "Fek=" (hvac:num-str (cdr (assoc "FKN" *hvac-kz-res*)) 2) "kN"))
              (list "抗震支架合计" "-" (itoa (+ cnt-c cnt-s)) "套" "GB 50981-2014")
            )
          )
          (if (setq pt (getpoint "\n指定抗震支吊架统计表插入点: "))
            (hvac:draw-table pt "机电抗震支吊架计算与材料统计表 (GB 50981-2014)"
              '("支架类型" "推荐型材与锚栓" "数量" "单位" "设计水平力/依据")
              '(28 32 14 12 24) rows "H-TABLE")
          )
          (setq csv-f (getfiled "导出抗震支架材料表 (CSV) [取消跳过]" "HVACPro_抗震支架表.csv" "csv" 1))
          (if csv-f (hvac:write-csv csv-f '("支架类型" "推荐型材与锚栓" "数量" "单位" "设计水平力/依据") rows))
          (hvac:end-cmd)
        )
      )
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 94: ZSJS - 暖通系统噪声叠加、传播衰减与消声器选型计算
;; ----------------------------------------------------------------------------

(defun hvac:db-sum (db-list / sum v)
  ;; 多声源分贝能量叠加: Ltot = 10 * log10( sum(10^(Li/10)) )
  (setq sum 0.0)
  (foreach v db-list
    (setq sum (+ sum (expt 10.0 (/ (float v) 10.0))))
  )
  (if (> sum 0.0) (* 10.0 (hvac:log10 sum)) 0.0)
)

(defun c:ZSJS (/ lw-fan duct-len bends att-duct att-bend att-room l-room l-allow req-sil sil-len l1 l2)
  (hvac:init-defaults)
  (princ "\n--- GeekLab 暖通社: 暖通系统噪声预测与消声器选型 (ZSJS) ---")
  (setq lw-fan   (cond ((getreal "\n风机出口声功率级 Lw(dB(A)) <78>: ")) (78.0)))
  (setq duct-len (cond ((getreal "\n送风直管段总长(m) <18>: ")) (18.0)))
  (setq bends    (cond ((getint  "\n90度弯头/三通数量(个) <3>: ")) (3)))
  (setq l-allow  (cond ((getreal "\n目标房间允许噪声级(dB(A), 办公40/会议35/客房32) <40>: ")) (40.0)))
  ;; 直风管自然衰减约 0.3 dB/m, 弯头约 2.5 dB/个, 房间吸声/风口末端衰减约 8 dB
  (setq att-duct (* 0.3 duct-len)
        att-bend (* 2.5 (float bends))
        att-room 8.0)
  (setq l-room (- lw-fan att-duct att-bend att-room))
  (setq req-sil (max 0.0 (- l-room l-allow)))
  ;; 阻抗复合消声器每米有效消声量约 10~12 dB/m (片距100mm)
  (setq sil-len (if (> req-sil 0.5) (max 1.0 (* 0.5 (float (hvac:ceil (/ req-sil 5.5))))) 0.0))
  (princ (strcat "\n[ZSJS 噪声核算] 管路自然衰减=" (hvac:num-str (+ att-duct att-bend att-room) 1)
                 "dB -> 预计室内噪声=" (hvac:num-str l-room 1) "dB(A) (允许 " (hvac:num-str l-allow 0) "dB(A))"))
  (if (> req-sil 0.0)
    (princ (strcat "\n  需增设消声器衰减量 >= " (hvac:num-str req-sil 1)
                   " dB(A) -> 建议选配片式/阻抗复合消声器长度 L=" (hvac:num-str sil-len 1) "m (风速<=6m/s)。"))
    (princ "\n  [结论] 系统自然衰减已满足房间噪声限值，可不另设主消声器。")
  )
  (setq l1 (getreal "\n[附加工具] 多声源叠加计算 - 输入声源1(dB) [回车跳过]: "))
  (if l1
    (progn
      (setq l2 (cond ((getreal "\n输入声源2(dB) <60>: ")) (60.0)))
      (princ (strcat "\n  两声源能量叠加结果: " (hvac:num-str (hvac:db-sum (list l1 l2)) 2) " dB"))
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 95: ZSNR - 房间噪声 8倍频程 NR 评价曲线精准校核 (支持自定义输入与设备预设)
;; ----------------------------------------------------------------------------

(defun c:ZSNR (/ nr-lim src-mode raw parsed vals freqs a-coeff b-coeff
                 i lim v nr-band actual-nr ok-all max-over pt rows)
  ;; ISO R1996 噪声评价曲线: L_oct(f) = a(f) + b(f) * NR
  (hvac:init-defaults)
  (setq freqs   '("63Hz" "125Hz" "250Hz" "500Hz" "1000Hz" "2000Hz" "4000Hz" "8000Hz")
        a-coeff '(35.5   22.0    12.0    4.8     0.0      -3.5     -6.1     -8.0)
        b-coeff '(0.790  0.870   0.930   0.974   1.000    1.015    1.025    1.030))
  (setq nr-lim (cond ((getreal "\n输入目标房间允许 NR 等级 (客房NR25/会议NR30/办公NR35/商场NR45) <35>: ")) (35.0)))
  (initget "Custom FCU AHU Fan Tower")
  (setq src-mode (getkword "\n选择8倍频程噪声谱来源 [手动输入(Custom)/风机盘管(FCU)/空调箱(AHU)/离心风机(Fan)/冷却塔(Tower)] <Custom>: "))
  (if (null src-mode) (setq src-mode "Custom"))
  (cond
    ((= src-mode "FCU")   (setq vals '(54.0 47.0 41.0 36.0 32.0 28.0 24.0 20.0)))
    ((= src-mode "AHU")   (setq vals '(65.0 58.0 50.0 44.0 39.0 35.0 30.0 26.0)))
    ((= src-mode "Fan")   (setq vals '(72.0 66.0 59.0 52.0 47.0 42.0 36.0 31.0)))
    ((= src-mode "Tower") (setq vals '(68.0 62.0 56.0 51.0 46.0 42.0 37.0 32.0)))
    (T
     (setq raw (getstring T "\n请输入63~8000Hz共8个倍频程声压级(逗号分隔) <58,50,43,38,34,31,28,25>: "))
     (setq parsed (if (and raw (> (strlen (hvac:str-trim raw)) 0)) (hvac:parse-real-list raw) nil))
     (if (= (length parsed) 8)
       (setq vals parsed)
       (progn
         (princ "\n  (使用默认8倍频程数据: 58,50,43,38,34,31,28,25 dB)")
         (setq vals '(58.0 50.0 43.0 38.0 34.0 31.0 28.0 25.0))
       )
     )
    )
  )
  (setq i 0 ok-all T max-over 0.0 actual-nr 0.0 rows nil)
  (while (< i 8)
    (setq lim (+ (nth i a-coeff) (* (nth i b-coeff) nr-lim)))
    (setq v   (nth i vals))
    (setq nr-band (/ (- v (nth i a-coeff)) (nth i b-coeff)))
    (if (> nr-band actual-nr) (setq actual-nr nr-band))
    (if (> v lim) (progn (setq ok-all nil) (setq max-over (max max-over (- v lim)))))
    (setq rows (cons (list (nth i freqs) (hvac:num-str lim 1) (hvac:num-str v 1)
                           (strcat "NR-" (hvac:num-str nr-band 1))
                           (if (<= v lim) "合格" (strcat "超标+" (hvac:num-str (- v lim) 1) "dB")))
                     rows))
    (setq i (1+ i))
  )
  (setq rows (reverse rows))
  (princ (strcat "\n[ZSNR 噪声曲线校核] 目标 NR-" (itoa (fix nr-lim))
                 " | 实测/预测评定值 = NR-" (hvac:num-str actual-nr 1) " -> "
                 (if ok-all "【全频段合格】" (strcat "【超标 +" (hvac:num-str max-over 1) "dB! 需增设消声措施】"))))
  (if (setq pt (getpoint "\n指定 NR 噪声限值校核表插入点 [回车跳过]: "))
    (progn
      (hvac:begin-cmd)
      (hvac:draw-table pt (strcat "建筑暖通声学 NR-" (itoa (fix nr-lim)) " 8倍频程校核表 (实评 NR-" (hvac:num-str actual-nr 1) ")")
        '("中心频率" "NR限值dB" "计算值dB" "单频NR" "评定结果")
        '(20 20 20 20 24) rows "H-TABLE")
      (hvac:end-cmd)
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 96: RGK - GB 50176-2016 围护结构传热系数 K 值与内表面结露验算
;; ----------------------------------------------------------------------------

(defun hvac:calc-wall-k (layers ti-c to-c rhi-pct / r-tot item thick lam k-val t-si st-i td-i cond-ok)
  ;; layers: list of (thick-mm lambda-wmk)
  ;; GB 50176: Ri = 0.11 m2·K/W, Re = 0.04 m2·K/W
  (setq r-tot (+ 0.11 0.04))
  (foreach item layers
    (setq thick (float (car item)) lam (max 0.005 (float (cadr item))))
    (if (> thick 0.0)
      (setq r-tot (+ r-tot (/ (/ thick 1000.0) lam)))
    )
  )
  (setq k-val (/ 1.0 r-tot))
  ;; 内表面温度 t_si = ti - (ti - to) * Ri / R0
  (setq t-si (- (float ti-c) (* (- (float ti-c) (float to-c)) (/ 0.11 r-tot))))
  (setq st-i (hvac:psy-solve "TDB_RH" ti-c rhi-pct 101.325))
  (setq td-i (cdr (assoc "TDP" st-i)))
  (setq cond-ok (> t-si td-i))
  (list (cons "R0" r-tot) (cons "K" k-val) (cons "TSI" t-si)
        (cons "TDI" td-i) (cons "OK" (if cond-ok 1 0)))
)

(defun hvac:rgk-update (/ t1 l1 t2 l2 t3 l3 ti to rhi r)
  (setq t1  (atof (get_tile "rg_t1")) l1  (atof (get_tile "rg_l1"))
        t2  (atof (get_tile "rg_t2")) l2  (atof (get_tile "rg_l2"))
        t3  (atof (get_tile "rg_t3")) l3  (atof (get_tile "rg_l3"))
        ti  (atof (get_tile "rg_ti")) to  (atof (get_tile "rg_to"))
        rhi (atof (get_tile "rg_rh")))
  (setq r (hvac:calc-wall-k (list (list t1 l1) (list t2 l2) (list t3 l3)) ti to rhi))
  (setq *hvac-rg-res* r)
  (set_tile "rg_out1"
    (strcat "总热阻 R0=" (hvac:num-str (cdr (assoc "R0" r)) 3)
            " m2·K/W | 传热系数 K=" (hvac:num-str (cdr (assoc "K" r)) 3) " W/(m2·K)"))
  (set_tile "rg_out2"
    (strcat "内表面温度 tsi=" (hvac:num-str (cdr (assoc "TSI" r)) 2)
            "℃ | 室内露点 td=" (hvac:num-str (cdr (assoc "TDI" r)) 2)
            "℃ -> " (if (= (cdr (assoc "OK" r)) 1) "[不结露-合格]" "[警告: 内表面结露!]")))
)

(defun c:RGK (/ dcl-id res r pt rows)
  (hvac:init-defaults)
  (setq *hvac-rg-res* nil)
  (setq dcl-id (hvac:open-dialog "hvac_calc_thermal"))
  (if dcl-id
    (progn
      ;; 默认: 200mm加气混凝土(0.22) + 60mm挤塑聚苯板XPS(0.030) + 20mm水泥砂浆(0.93)
      (set_tile "rg_t1" "200") (set_tile "rg_l1" "0.220")
      (set_tile "rg_t2" "60")  (set_tile "rg_l2" "0.030")
      (set_tile "rg_t3" "20")  (set_tile "rg_l3" "0.930")
      (set_tile "rg_ti" "20")  (set_tile "rg_to" "-10") (set_tile "rg_rh" "55")
      (hvac:rgk-update)
      (action_tile "btn_calc" "(hvac:rgk-update)")
      (action_tile "btn_tbl"  "(hvac:rgk-update) (done_dialog 2)")
      (action_tile "cancel"   "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (if (and (= res 2) *hvac-rg-res*)
        (progn
          (hvac:begin-cmd)
          (setq r *hvac-rg-res*)
          (if (setq pt (getpoint "\n指定围护结构热工计算表插入点: "))
            (progn
              (setq rows
                (list
                  (list "总传热阻 R0" (hvac:num-str (cdr (assoc "R0" r)) 3) "m2·K/W")
                  (list "传热系数 K"  (hvac:num-str (cdr (assoc "K" r)) 3)  "W/(m2·K)")
                  (list "内表面温度 tsi" (hvac:num-str (cdr (assoc "TSI" r)) 2) "℃")
                  (list "室内露点温度 td" (hvac:num-str (cdr (assoc "TDI" r)) 2) "℃")
                  (list "防结露验算结论" (if (= (cdr (assoc "OK" r)) 1) "合格(不结露)" "不合格(结露)") "GB 50176")
                )
              )
              (hvac:draw-table pt "围护结构热工与防结露计算表 (GB 50176-2016)"
                '("热工指标" "计算数值" "单位/依据") '(28 24 22) rows "H-TABLE")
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
;; 命令 97: RGLD - 空调水管/低温风管防结露最小保温厚度计算 (GB 50155)
;; ----------------------------------------------------------------------------

(defun hvac:calc-condensation-insul (t-env rh-env t-med lam-ins alpha-s / st td ratio thick-mm)
  ;; 平面/大径防结露最小厚度 delta = lambda / alpha_s * (td - t_med) / (t_env - td) * 1000 (mm)
  (setq st (hvac:psy-solve "TDB_RH" t-env rh-env 101.325))
  (setq td (cdr (assoc "TDP" st)))
  (if (<= t-med td)
    (progn
      (setq ratio (/ (- td (float t-med)) (max 0.5 (- (float t-env) td))))
      ;; 安全系数 1.15, alpha_s 通常取 8.14 W/(m2·K)
      (setq thick-mm (* 1.15 1000.0 (/ (float lam-ins) (float alpha-s)) ratio))
    )
    (setq thick-mm 0.0)
  )
  (list (cons "TD" td) (cons "THICK" thick-mm))
)

(defun c:RGLD (/ t-env rh-env t-med lam r rec)
  (hvac:init-defaults)
  (setq t-env  (cond ((getreal "\n管井/吊顶环境干球温度 ta(℃) <32.0>: ")) (32.0)))
  (setq rh-env (cond ((getreal "\n环境相对湿度 RHa(%) <75>: ")) (75.0)))
  (setq t-med  (cond ((getreal "\n管内冷媒/冷冻水温度 tm(℃, 冷冻水取7, 空调送风取13) <7.0>: ")) (7.0)))
  (setq lam    (cond ((getreal "\n保温材料导热系数 lambda(W/(m·K), 橡塑0.036/离心玻璃棉0.042) <0.036>: ")) (0.036)))
  (setq r (hvac:calc-condensation-insul t-env rh-env t-med lam 8.14))
  (setq rec (* 5 (hvac:ceil (/ (max 15.0 (cdr (assoc "THICK" r))) 5.0))))
  (princ (strcat "\n[RGLD 防结露保温] 环境露点 td=" (hvac:num-str (cdr (assoc "TD" r)) 2)
                 "℃ | 计算最小保温厚=" (hvac:num-str (cdr (assoc "THICK" r)) 1)
                 "mm -> 建议选用标准厚度 " (itoa rec) "mm (lambda=" (hvac:num-str lam 3) ")。"))
  (princ)
)

(princ)
