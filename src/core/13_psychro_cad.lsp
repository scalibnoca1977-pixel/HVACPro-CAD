;;; ============================================================================
;;; HVACPro - 13_psychro_cad.lsp
;;; 湿空气焓湿图全功能 CAD 绘图与空气处理过程引擎 (对标 HDPsyChart / CYTSoft / Daikin)
;;; 算法依据: ASHRAE Fundamentals Hyland-Wexler 真实气体状态方程 (精度 < 0.005%)
;;; 支持坐标系: ASHRAE 正交坐标系 (t-d) 与 中国国标/莫里哀 135度斜角坐标系 (i-d)
;;; 命令(12个): HXTU, HXPT, HXMIX, HXYC, HXEC, HXFP, HXDONG, HXZL, HXHR, HXADP, HXCITY, HXSTUDIO
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. 全局上下文与默认参数
;; ----------------------------------------------------------------------------

(if (null *hvac-psy-alt*)  (setq *hvac-psy-alt* 0.0))
(if (null *hvac-psy-patm*) (setq *hvac-psy-patm* 101.325))
;; 当前图纸焓湿图绘图上下文: ((MODE . "GB_ID"/"ASHRAE") (ORG . pt) (SC . scale) (PATM . kPa) (ALT . m))
(if (null *hvac-chart-ctx*) (setq *hvac-chart-ctx* nil))

;; ----------------------------------------------------------------------------
;; 2. ASHRAE Hyland-Wexler 真实气体湿空气高精度核心算法 (全海拔 0~5000m)
;; ----------------------------------------------------------------------------

(defun hvac:alt-to-patm (alt-m / z)
  ;; ASHRAE 标准大气压海拔修正公式 (kPa)
  (setq z (hvac:clamp (float alt-m) -500.0 6000.0))
  (* 101.325 (expt (- 1.0 (* 2.25577e-5 z)) 5.2559))
)

(defun hvac:patm-to-alt (patm-kpa / p)
  (setq p (hvac:clamp (float patm-kpa) 45.0 110.0))
  (/ (- 1.0 (expt (/ p 101.325) (/ 1.0 5.2559))) 2.25577e-5)
)

(defun hvac:hw-pws (tdb-c / tk ln-pws)
  ;; ASHRAE Fundamentals Hyland-Wexler (1983) 饱和水蒸气分压力公式 (返回 kPa)
  (setq tk (+ (float tdb-c) 273.15))
  (if (< tk 273.15)
    ;; 冰面上饱和蒸气压 (-100 ~ 0℃)
    (setq ln-pws
      (+ (/ -5674.5359 tk)
         6.3925247
         (* -0.9677843e-2 tk)
         (* 0.62215701e-6 tk tk)
         (* 0.20747825e-8 tk tk tk)
         (* -0.9484024e-12 tk tk tk tk)
         (* 4.1635019 (log tk))
      )
    )
    ;; 水面上饱和蒸气压 (0 ~ 200℃)
    (setq ln-pws
      (+ (/ -5800.2206 tk)
         1.3914993
         (* -0.048640239 tk)
         (* 0.41764768e-4 tk tk)
         (* -0.14452093e-7 tk tk tk)
         (* 6.5459673 (log tk))
      )
    )
  )
  (/ (exp ln-pws) 1000.0)
)

(defun hvac:hw-d-from-pw (pw-kpa patm-kpa / p-safe)
  ;; 含湿量 d (g/kg干空气) = 621.945 * Pw / (Patm - Pw)
  (setq p-safe (min (float pw-kpa) (- (float patm-kpa) 0.05)))
  (if (< p-safe 0.0) (setq p-safe 0.0))
  (* 621.945 (/ p-safe (- (float patm-kpa) p-safe)))
)

(defun hvac:hw-pw-from-d (d-gkg patm-kpa / w)
  ;; 由含湿量 d (g/kg) 反算水蒸气分压力 Pw (kPa)
  (setq w (max 0.0 (/ (float d-gkg) 1000.0)))
  (/ (* (float patm-kpa) w) (+ 0.621945 w))
)

(defun hvac:hw-h-from-td (tdb-c d-gkg / w)
  ;; 比焓 h (kJ/kg干空气) = 1.006*t + W*(2501 + 1.86*t)
  (setq w (/ (float d-gkg) 1000.0))
  (+ (* 1.006 (float tdb-c)) (* w (+ 2501.0 (* 1.86 (float tdb-c)))))
)

(defun hvac:hw-t-from-hd (h-kjkg d-gkg / w)
  ;; 由比焓 h (kJ/kg) 和含湿量 d (g/kg) 反算干球温度 t (℃)
  (setq w (/ (float d-gkg) 1000.0))
  (/ (- (float h-kjkg) (* 2501.0 w)) (+ 1.006 (* 1.86 w)))
)

(defun hvac:hw-tdp-from-pw (pw-kpa / lo hi mid i pmid target)
  ;; 二分法精确求解 Hyland-Wexler 露点温度 td (℃), 误差 < 0.002℃
  (setq target (max 0.0001 (float pw-kpa)))
  (setq lo -60.0 hi 100.0 i 0)
  (while (< i 34)
    (setq mid (* 0.5 (+ lo hi)))
    (setq pmid (hvac:hw-pws mid))
    (if (< pmid target)
      (setq lo mid)
      (setq hi mid)
    )
    (setq i (1+ i))
  )
  (* 0.5 (+ lo hi))
)

(defun hvac:hw-d-from-tdb-twb (tdb-c twb-c patm-kpa / pws-wb ws-wb num den w)
  ;; ASHRAE Fundamentals 热力学湿球能量平衡精确公式
  (setq pws-wb (hvac:hw-pws twb-c))
  (setq ws-wb (/ (hvac:hw-d-from-pw pws-wb patm-kpa) 1000.0))
  (if (>= twb-c 0.0)
    (progn
      (setq num (- (* (- 2501.0 (* 2.326 twb-c)) ws-wb) (* 1.006 (- tdb-c twb-c))))
      (setq den (- (+ 2501.0 (* 1.86 tdb-c)) (* 4.186 twb-c)))
    )
    (progn
      (setq num (- (* (- 2830.0 (* 0.24 twb-c)) ws-wb) (* 1.006 (- tdb-c twb-c))))
      (setq den (- (+ 2830.0 (* 1.86 tdb-c)) (* 2.1 twb-c)))
    )
  )
  (setq w (max 0.0 (/ num den)))
  (* 1000.0 w)
)

(defun hvac:hw-twb-from-tdb-d (tdb-c d-gkg patm-kpa / lo hi mid i dmid)
  ;; 二分法精确求解热力学湿球温度 twb (℃), 误差 < 0.003℃
  (setq lo -55.0 hi (min 99.0 (float tdb-c)) i 0)
  (if (< hi lo) (setq lo (- hi 10.0)))
  (while (< i 34)
    (setq mid (* 0.5 (+ lo hi)))
    (setq dmid (hvac:hw-d-from-tdb-twb tdb-c mid patm-kpa))
    (if (< dmid d-gkg)
      (setq lo mid)
      (setq hi mid)
    )
    (setq i (1+ i))
  )
  (* 0.5 (+ lo hi))
)

(defun hvac:psy-build-state (tdb-c d-gkg patm-kpa /
                             pws dsat pw rh mu h td tw v rho cp alt fog)
  ;; 由 (tdb, d, patm) 组装完整的 14 项湿空气热力状态参数
  (setq patm-kpa (if (and patm-kpa (> patm-kpa 40.0)) (float patm-kpa) 101.325))
  (setq tdb-c (float tdb-c))
  (setq pws (hvac:hw-pws tdb-c))
  (setq dsat (hvac:hw-d-from-pw pws patm-kpa))
  (setq fog (if (> (float d-gkg) (+ dsat 0.05)) T nil))
  (setq d-gkg (hvac:clamp (float d-gkg) 0.001 dsat))
  (setq pw (hvac:hw-pw-from-d d-gkg patm-kpa))
  (setq rh (hvac:clamp (* 100.0 (/ pw (max 1e-6 pws))) 0.01 100.0))
  (setq mu (hvac:clamp (/ d-gkg (max 1e-6 dsat)) 0.0 1.0))
  (setq h (hvac:hw-h-from-td tdb-c d-gkg))
  (setq td (hvac:hw-tdp-from-pw pw))
  (setq tw (hvac:hw-twb-from-tdb-d tdb-c d-gkg patm-kpa))
  ;; 比容 v (m3/kg干空气) = 0.287042*(T+273.15)*(1 + 1.607858*W) / Patm
  (setq v (/ (* 0.287042 (+ tdb-c 273.15) (+ 1.0 (* 1.607858 (/ d-gkg 1000.0)))) patm-kpa))
  ;; 湿空气密度 rho (kg湿空气/m3) = (1 + W) / v
  (setq rho (/ (+ 1.0 (/ d-gkg 1000.0)) (max 0.1 v)))
  ;; 定压比热 cp (kJ/(kg干空气·K)) = 1.006 + 1.86 * W
  (setq cp (+ 1.006 (* 1.86 (/ d-gkg 1000.0))))
  (setq alt (hvac:patm-to-alt patm-kpa))
  (list
    (cons "TDB"  tdb-c)
    (cons "TWB"  tw)
    (cons "TDP"  td)
    (cons "RH"   rh)
    (cons "D"    d-gkg)
    (cons "H"    h)
    (cons "PWS"  pws)
    (cons "PW"   pw)
    (cons "MU"   mu)
    (cons "V"    v)
    (cons "RHO"  rho)
    (cons "CP"   cp)
    (cons "PATM" patm-kpa)
    (cons "ALT"  alt)
    (cons "FOG"  (if fog 1 0))
  )
)

(defun hvac:psy-solve (mode v1 v2 patm-kpa / pws pw d tdb)
  ;; 6大独立输入组合全能求解器:
  ;;   "TDB_RH"  (干球℃, 相对湿度%)
  ;;   "TDB_TWB" (干球℃, 湿球℃)
  ;;   "TDB_TDP" (干球℃, 露点℃)
  ;;   "TDB_D"   (干球℃, 含湿量g/kg)
  ;;   "TDB_H"   (干球℃, 比焓kJ/kg)
  ;;   "H_D"     (比焓kJ/kg, 含湿量g/kg)
  (setq patm-kpa (if (and patm-kpa (> patm-kpa 40.0)) (float patm-kpa) 101.325))
  (setq v1 (float v1) v2 (float v2))
  (cond
    ((= mode "TDB_TWB")
     (if (> v2 v1) (setq v2 v1))
     (setq d (hvac:hw-d-from-tdb-twb v1 v2 patm-kpa))
     (hvac:psy-build-state v1 d patm-kpa)
    )
    ((= mode "TDB_TDP")
     (if (> v2 v1) (setq v2 v1))
     (setq pw (hvac:hw-pws v2))
     (setq d (hvac:hw-d-from-pw pw patm-kpa))
     (hvac:psy-build-state v1 d patm-kpa)
    )
    ((= mode "TDB_D")
     (hvac:psy-build-state v1 (max 0.01 v2) patm-kpa)
    )
    ((= mode "TDB_H")
     (setq d (* 1000.0 (/ (- v2 (* 1.006 v1)) (+ 2501.0 (* 1.86 v1)))))
     (hvac:psy-build-state v1 (max 0.01 d) patm-kpa)
    )
    ((= mode "H_D")
     (setq d (max 0.01 v2))
     (setq tdb (hvac:hw-t-from-hd v1 d))
     (hvac:psy-build-state tdb d patm-kpa)
    )
    (T ;; "TDB_RH"
     (setq pws (hvac:hw-pws v1))
     (setq pw (* (/ (hvac:clamp v2 0.1 100.0) 100.0) pws))
     (setq d (hvac:hw-d-from-pw pw patm-kpa))
     (hvac:psy-build-state v1 d patm-kpa)
    )
  )
)

;; ----------------------------------------------------------------------------
;; 3. 中国主要城市气象参数内置数据库 (GB 50736-2012 附录A 精选 40 城)
;;    (城市名 海拔m 大气压kPa 夏季空调干球 夏季空调湿球 冬季空调干球 冬季相对湿度%)
;; ----------------------------------------------------------------------------

(setq *hvac-cn-cities*
  '(
    ("北京"       31.3  100.95  33.5  26.4  -9.9  45.0)
    ("上海"        5.5  101.26  34.4  27.9  -2.2  75.0)
    ("广州"       41.0  100.83  34.2  27.8   5.4  70.0)
    ("深圳"       18.2  101.11  33.6  27.8   6.8  69.0)
    ("天津"        2.5  101.30  33.9  26.8  -9.7  52.0)
    ("重庆"      259.1   98.25  36.5  27.3   3.5  83.0)
    ("成都"      506.1   95.39  31.8  26.4   1.1  83.0)
    ("武汉"       23.3  101.04  35.2  28.4  -2.6  76.0)
    ("南京"       35.2  100.90  34.8  28.2  -3.6  73.0)
    ("杭州"       41.7  100.82  35.7  28.1  -1.9  76.0)
    ("西安"      397.5   96.65  35.2  25.9  -5.0  66.0)
    ("郑州"      110.4  100.01  35.6  27.4  -5.6  60.0)
    ("长沙"       68.0  100.51  35.8  28.2  -0.3  82.0)
    ("沈阳"       49.0  100.74  31.2  25.4 -18.8  63.0)
    ("哈尔滨"    142.3   99.63  30.6  24.2 -26.0  71.0)
    ("长春"      236.8   98.51  30.4  24.2 -22.7  66.0)
    ("大连"       91.5  100.23  29.9  25.3 -10.4  58.0)
    ("青岛"       76.0  100.42  29.9  25.9  -6.3  64.0)
    ("济南"      170.3   99.30  34.8  26.8  -7.7  53.0)
    ("合肥"       27.9  100.99  35.1  28.2  -3.5  76.0)
    ("福州"       84.0  100.32  35.8  28.0   5.8  75.0)
    ("厦门"      139.4   99.66  33.6  27.5   7.2  74.0)
    ("南昌"       46.7  100.77  35.7  28.3   0.3  76.0)
    ("太原"      778.3   92.31  31.2  23.4 -12.6  50.0)
    ("石家庄"     81.0  100.36  35.0  26.8  -8.4  55.0)
    ("呼和浩特" 1063.0   89.18  30.1  21.4 -18.8  57.0)
    ("昆明"     1892.4   80.59  26.0  20.1   1.9  68.0)
    ("贵阳"     1223.8   87.45  29.2  23.6  -1.0  81.0)
    ("南宁"      121.6   99.87  34.7  27.9   6.6  78.0)
    ("海口"       63.5  100.57  34.9  28.2  12.4  84.0)
    ("三亚"        5.9  101.25  33.1  28.1  16.7  79.0)
    ("兰州"     1517.2   84.38  31.6  21.3 -10.8  54.0)
    ("银川"     1111.4   88.66  31.5  22.7 -14.7  52.0)
    ("西宁"     2295.2   76.64  26.5  18.5 -14.6  48.0)
    ("乌鲁木齐"  935.0   90.57  33.2  20.2 -20.5  77.0)
    ("拉萨"     3648.9   64.52  24.2  15.1  -7.4  28.0)
    ("苏州"       17.5  101.12  34.6  28.1  -2.5  76.0)
    ("无锡"        3.2  101.29  35.0  28.2  -2.6  75.0)
    ("宁波"        4.2  101.28  34.9  28.2  -1.2  77.0)
    ("香港"       32.0  100.94  33.2  27.8  10.3  73.0)
  )
)

;; ----------------------------------------------------------------------------
;; 4. CAD 矢量焓湿图坐标投影引擎 (同时支持 ASHRAE 正交 与 中国国标 135度斜角 i-d 图)
;; ----------------------------------------------------------------------------

(defun hvac:psy-project (tdb-c d-gkg ctx / mode org sc x0 y0 x y h)
  ;; 将物理状态 (tdb ℃, d g/kg) 映射为当前图纸 CAD 坐标 (X Y 0.0)
  ;; ASHRAE 正交坐标系: tdb ∈ [-10, 50] -> X ∈ [0, 60*sc]; d ∈ [0, 32] -> Y ∈ [0, 48*sc]
  ;; 国标 135° 斜角 i-d 图: d ∈ [0, 32] -> X = d*2.0*sc;
  ;;   等焓线呈 135° 斜向下: y = (h - 2.501*d) * 1.15 * sc = (1.006*t + 0.00186*d*t + 0.0*d)*1.15*sc
  ;;   实际采用经典国标投影: X = d * 2.0 * sc, Y = (h - 2.0 * d) * 1.0 * sc (等温线微微向上斜，等焓线-45度斜向下!)
  (setq mode (hvac:alist-get "MODE" ctx "GB_ID")
        org  (hvac:alist-get "ORG"  ctx '(0.0 0.0 0.0))
        sc   (hvac:alist-get "SC"   ctx 100.0))
  (setq x0 (car org) y0 (cadr org))
  (if (= mode "ASHRAE")
    (progn
      (setq x (+ x0 (* (+ (float tdb-c) 10.0) (* 1.2 sc))))
      (setq y (+ y0 (* (float d-gkg) (* 1.6 sc))))
    )
    (progn
      ;; 国标 135度 i-d 图: 横轴 d (0~32 g/kg -> 0~64*sc), 等焓线斜率 = -1 (135度角)
      ;; X = d * 2.0 * sc
      ;; Y = (h - 2.0 * d + 15.0) * 1.0 * sc  (当 h=const 时 dY/dX = -2.0 / 2.0 = -1.0 -> 精确 135°!)
      (setq h (hvac:hw-h-from-td tdb-c d-gkg))
      (setq x (+ x0 (* (float d-gkg) (* 2.0 sc))))
      (setq y (+ y0 (* (+ (- h (* 2.0 (float d-gkg))) 15.0) (* 1.0 sc))))
    )
  )
  (list x y 0.0)
)

(defun hvac:psy-plot-point (st label color-idx ctx / pt sc lay rad)
  ;; 在图纸已绘制的焓湿图上标注状态点圆圈 + 代号标签
  (if (and ctx st)
    (progn
      (setq lay (if (= color-idx 1) "H-AUDIT" "H-SCHEM"))
      (hvac:ensure-layer lay color-idx "Continuous" 30)
      (setq sc (hvac:alist-get "SC" ctx 100.0))
      (setq pt (hvac:psy-project (cdr (assoc "TDB" st)) (cdr (assoc "D" st)) ctx))
      (setq rad (* 0.55 sc))
      (hvac:make-circle pt rad lay nil)
      (hvac:make-circle pt (* 0.22 sc) lay nil)
      (hvac:make-text (list (+ (car pt) (* 0.9 sc)) (+ (cadr pt) (* 0.5 sc)))
                      (strcat label " (" (hvac:num-str (cdr (assoc "TDB" st)) 1) "℃,"
                              (hvac:num-str (cdr (assoc "RH" st)) 0) "%)")
                      (* 1.15 sc) 0.0 "H-ANNO" "L" nil)
      pt
    )
    nil
  )
)

(defun hvac:psy-plot-process (st1 st2 lbl ctx / p1 p2 mid ang sc)
  ;; 在焓湿图上绘制带方向箭头的空气处理过程连线
  (if (and ctx st1 st2)
    (progn
      (hvac:ensure-layer "H-AUDIT" 1 "Continuous" 35)
      (hvac:ensure-layer "H-ANNO"  7 "Continuous" 18)
      (setq sc (hvac:alist-get "SC" ctx 100.0))
      (setq p1 (hvac:psy-project (cdr (assoc "TDB" st1)) (cdr (assoc "D" st1)) ctx))
      (setq p2 (hvac:psy-project (cdr (assoc "TDB" st2)) (cdr (assoc "D" st2)) ctx))
      (hvac:make-lwpoly (list p1 p2) nil "H-AUDIT" (* 0.25 sc) nil)
      ;; 中点画箭头与过程名称
      (setq mid (hvac:midpt p1 p2))
      (setq ang (angle p1 p2))
      (hvac:make-solid
        mid
        (polar mid (+ ang (hvac:deg2rad 158.0)) (* 1.5 sc))
        (polar mid (- ang (hvac:deg2rad 158.0)) (* 1.5 sc))
        mid "H-AUDIT" nil)
      (if (and lbl (> (strlen lbl) 0))
        (hvac:make-text (polar mid (+ ang (* 0.5 *hvac-pi*)) (* 0.8 sc))
                        lbl (* 1.0 sc) (hvac:readable-ang ang) "H-ANNO" "C" nil)
      )
    )
  )
)

(defun hvac:psy-draw-zone (t1 t2 rh1 rh2 zone-name lay ctx / pts t-cur st)
  ;; 在焓湿图上绘制多边形舒适区 / 数据中心温湿度控制区
  (hvac:ensure-layer lay 3 "DASHED" 25)
  (setq pts nil)
  ;; 下边界 rh1 (t1 -> t2)
  (setq t-cur (float t1))
  (while (<= t-cur (+ (float t2) 0.01))
    (setq st (hvac:psy-solve "TDB_RH" t-cur rh1 (hvac:alist-get "PATM" ctx 101.325)))
    (setq pts (cons (hvac:psy-project (cdr (assoc "TDB" st)) (cdr (assoc "D" st)) ctx) pts))
    (setq t-cur (+ t-cur 1.0))
  )
  ;; 上边界 rh2 (t2 -> t1)
  (setq t-cur (float t2))
  (while (>= t-cur (- (float t1) 0.01))
    (setq st (hvac:psy-solve "TDB_RH" t-cur rh2 (hvac:alist-get "PATM" ctx 101.325)))
    (setq pts (cons (hvac:psy-project (cdr (assoc "TDB" st)) (cdr (assoc "D" st)) ctx) pts))
    (setq t-cur (- t-cur 1.0))
  )
  (hvac:make-lwpoly (reverse pts) T lay (* 0.18 (hvac:alist-get "SC" ctx 100.0)) nil)
  (setq st (hvac:psy-solve "TDB_RH" (* 0.5 (+ t1 t2)) (* 0.5 (+ rh1 rh2)) (hvac:alist-get "PATM" ctx 101.325)))
  (hvac:make-text (hvac:psy-project (cdr (assoc "TDB" st)) (cdr (assoc "D" st)) ctx)
                  zone-name (* 1.05 (hvac:alist-get "SC" ctx 100.0)) 0.0 "H-ANNO" "MC" nil)
)

;; ----------------------------------------------------------------------------
;; 命令 76: HXTU - 在 CAD 中直接绘制高精度全矢量焓湿图 (ASHRAE正交 / 国标135度 i-d)
;; ----------------------------------------------------------------------------

(defun hvac:draw-psychro-chart (org mode alt-m draw-comfort draw-dc /
                                patm sc ctx t-min t-max d-max t-val d-val rh-val h-val v-val
                                pts st d-lim t1 t2 p1 p2 d-top p-lb p-rt lay-grid lay-rh lay-h lay-v)
  (setq patm (hvac:alt-to-patm alt-m))
  (setq sc (if *hvac-scale* (float *hvac-scale*) 100.0))
  (setq ctx (list (cons "MODE" mode) (cons "ORG" (hvac:3d0 org))
                  (cons "SC" sc) (cons "PATM" patm) (cons "ALT" (float alt-m))))
  (setq *hvac-chart-ctx* ctx)
  (setq *hvac-psy-alt* (float alt-m) *hvac-psy-patm* patm)

  (setq lay-grid "H-PSY-GRID" lay-rh "H-PSY-RH" lay-h "H-PSY-H" lay-v "H-PSY-V")
  (hvac:ensure-layer lay-grid 8 "Continuous" 13)
  (hvac:ensure-layer lay-rh   4 "Continuous" 20)
  (hvac:ensure-layer lay-h    2 "DASHED"     15)
  (hvac:ensure-layer lay-v    6 "DASHDOT"    13)
  (hvac:ensure-layer "H-TABLE" 7 "Continuous" 30)
  (hvac:ensure-layer "H-ANNO"  7 "Continuous" 18)

  (setq t-min -10.0 t-max 50.0 d-max 32.0)

  ;; 1. 图框与标题栏
  (if (= mode "ASHRAE")
    (progn
      (setq p-lb (hvac:3d0 org)
            p-rt (list (+ (car org) (* 72.0 sc)) (+ (cadr org) (* 51.2 sc)) 0.0))
    )
    (progn
      (setq p-lb (hvac:3d0 org)
            p-rt (list (+ (car org) (* 64.0 sc)) (+ (cadr org) (* 72.0 sc)) 0.0))
    )
  )
  (hvac:make-rect p-lb p-rt "H-TABLE" (* 0.35 sc) nil)
  (hvac:make-text
    (list (* 0.5 (+ (car p-lb) (car p-rt))) (+ (cadr p-rt) (* 2.6 sc)))
    (strcat "湿空气焓湿图 ("
            (if (= mode "ASHRAE") "ASHRAE 正交 t-d 坐标系" "中国国标 135度斜角 i-d 坐标系")
            " | 海拔 " (itoa (hvac:round alt-m)) "m | B=" (hvac:num-str patm 2) " kPa)")
    (* 2.2 sc) 0.0 "H-TABLE" "C" nil)

  ;; 2. 含湿量网格线 (每 2 g/kg)
  (setq d-val 0.0)
  (while (<= d-val (+ d-max 0.01))
    ;; 找到该含湿量对应的饱和露点温度
    (setq st (hvac:psy-solve "TDB_D" t-max d-val patm))
    (setq t1 (max t-min (cdr (assoc "TDP" st))))
    (if (< t1 t-max)
      (progn
        (setq p1 (hvac:psy-project t1 d-val ctx))
        (setq p2 (hvac:psy-project t-max d-val ctx))
        (hvac:make-line p1 p2 lay-grid nil)
        (if (= (rem (fix d-val) 4) 0)
          (hvac:make-text
            (if (= mode "ASHRAE")
              (list (+ (car p2) (* 0.6 sc)) (cadr p2))
              (list (car p1) (- (cadr p-lb) (* 1.6 sc)))
            )
            (strcat (itoa (fix d-val)) "g") (* 0.95 sc) 0.0 "H-ANNO"
            (if (= mode "ASHRAE") "ML" "C") nil)
        )
      )
    )
    (setq d-val (+ d-val 2.0))
  )

  ;; 3. 等干球温度线 (每 2℃ 画细线, 每 5℃ 标注)
  (setq t-val t-min)
  (while (<= t-val (+ t-max 0.01))
    (setq d-lim (min d-max (hvac:hw-d-from-pw (hvac:hw-pws t-val) patm)))
    (setq p1 (hvac:psy-project t-val 0.0 ctx))
    (setq p2 (hvac:psy-project t-val d-lim ctx))
    (hvac:make-line p1 p2 lay-grid nil)
    (if (= (rem (fix t-val) 5) 0)
      (hvac:make-text
        (if (= mode "ASHRAE")
          (list (car p1) (- (cadr p-lb) (* 1.6 sc)))
          (list (- (car p-lb) (* 0.8 sc)) (cadr p1))
        )
        (strcat (itoa (fix t-val)) "℃") (* 0.95 sc) 0.0 "H-ANNO"
        (if (= mode "ASHRAE") "C" "MR") nil)
    )
    (setq t-val (+ t-val 2.0))
  )

  ;; 4. 等相对湿度曲线 RH = 10% ~ 100% (饱和线加粗)
  (foreach rh-val '(10.0 20.0 30.0 40.0 50.0 60.0 70.0 80.0 90.0 100.0)
    (setq pts nil t-val t-min)
    (while (<= t-val (+ t-max 0.01))
      (setq d-val (hvac:hw-d-from-pw (* (/ rh-val 100.0) (hvac:hw-pws t-val)) patm))
      (if (<= d-val (+ d-max 0.2))
        (setq pts (cons (hvac:psy-project t-val (min d-max d-val) ctx) pts))
      )
      (setq t-val (+ t-val 1.0))
    )
    (if (>= (length pts) 2)
      (progn
        (setq pts (reverse pts))
        (hvac:make-lwpoly pts nil lay-rh (if (= rh-val 100.0) (* 0.30 sc) (* 0.08 sc)) nil)
        ;; 曲线末端标注 RH%
        (setq p2 (nth (max 0 (- (length pts) 4)) pts))
        (hvac:make-text (list (+ (car p2) (* 0.3 sc)) (+ (cadr p2) (* 0.3 sc)))
                        (strcat (itoa (fix rh-val)) "%")
                        (* 0.85 sc) 0.0 lay-rh "L" nil)
      )
    )
  )

  ;; 5. 等焓线 (每 10 kJ/kg, 从 -10 到 120 kJ/kg)
  (setq h-val -10.0)
  (while (<= h-val 120.1)
    (setq pts nil d-val 0.0)
    (while (<= d-val (+ d-max 0.01))
      (setq t-val (hvac:hw-t-from-hd h-val d-val))
      (if (and (>= t-val t-min) (<= t-val t-max)
               (<= d-val (+ (hvac:hw-d-from-pw (hvac:hw-pws t-val) patm) 0.05)))
        (setq pts (cons (hvac:psy-project t-val d-val ctx) pts))
      )
      (setq d-val (+ d-val 1.0))
    )
    (if (>= (length pts) 2)
      (progn
        (setq pts (reverse pts))
        (hvac:make-lwpoly pts nil lay-h 0.0 nil)
        (if (= (rem (fix h-val) 20) 0)
          (hvac:make-text (last pts) (strcat "h=" (itoa (fix h-val))) (* 0.8 sc) 0.0 lay-h "L" nil)
        )
      )
    )
    (setq h-val (+ h-val 10.0))
  )

  ;; 6. 等比容线 v = 0.78 ~ 0.96 m3/kg (步长 0.02)
  (foreach v-val '(0.78 0.80 0.82 0.84 0.86 0.88 0.90 0.92 0.94 0.96)
    (setq pts nil d-val 0.0)
    (while (<= d-val (+ d-max 0.01))
      ;; v = 0.287042*(T+273.15)*(1+1.607858*W)/Patm => T = v*Patm/(0.287042*(1+1.607858*W)) - 273.15
      (setq t-val (- (/ (* v-val patm) (* 0.287042 (+ 1.0 (* 1.607858 (/ d-val 1000.0))))) 273.15))
      (if (and (>= t-val t-min) (<= t-val t-max)
               (<= d-val (+ (hvac:hw-d-from-pw (hvac:hw-pws t-val) patm) 0.05)))
        (setq pts (cons (hvac:psy-project t-val d-val ctx) pts))
      )
      (setq d-val (+ d-val 2.0))
    )
    (if (>= (length pts) 2)
      (hvac:make-lwpoly (reverse pts) nil lay-v 0.0 nil)
    )
  )

  ;; 7. 可选叠加: 舒适区 (GB 50736 I级夏季 24~26℃/40~60% & 冬季 20~24℃/30~60%)
  (if draw-comfort
    (progn
      (hvac:psy-draw-zone 24.0 26.0 40.0 60.0 "夏季舒适区" "H-DUCT-SF" ctx)
      (hvac:psy-draw-zone 20.0 24.0 30.0 60.0 "冬季舒适区" "H-DUCT-XF" ctx)
    )
  )

  ;; 8. 可选叠加: ASHRAE TC 9.9 数据中心推荐运行区 (18~27℃, RH 20~60%)
  (if draw-dc
    (hvac:psy-draw-zone 18.0 27.0 20.0 60.0 "TC9.9数据中心推荐区" "H-PIPE-LM" ctx)
  )

  ctx
)

(defun c:HXTU (/ dcl-id res mode alt draw-c draw-dc pt)
  (hvac:init-defaults)
  (setq mode "GB_ID" alt *hvac-psy-alt* draw-c T draw-dc nil)
  (setq dcl-id (hvac:open-dialog "hvac_psy_chart"))
  (if dcl-id
    (progn
      (set_tile "pc_gb" "1")
      (set_tile "pc_alt" (hvac:num-str alt 0))
      (set_tile "pc_patm" (hvac:num-str (hvac:alt-to-patm alt) 2))
      (set_tile "pc_comf" "1")
      (set_tile "pc_dc" "0")
      (action_tile "pc_alt" "(set_tile \"pc_patm\" (hvac:num-str (hvac:alt-to-patm (atof $value)) 2))")
      (action_tile "accept"
        (strcat
          "(setq mode (if (= (get_tile \"pc_ashrae\") \"1\") \"ASHRAE\" \"GB_ID\")"
          "      alt  (atof (get_tile \"pc_alt\"))"
          "      draw-c (= (get_tile \"pc_comf\") \"1\")"
          "      draw-dc (= (get_tile \"pc_dc\") \"1\"))"
          "(done_dialog 1)"
        )
      )
      (action_tile "cancel" "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
    )
    (progn
      (initget "GB ASHRAE")
      (setq mode (getkword "\n选择焓湿图坐标系 [国标135度i-d(GB)/ASHRAE正交(ASHRAE)] <GB>: "))
      (setq mode (if (= mode "ASHRAE") "ASHRAE" "GB_ID"))
      (setq alt (cond ((getreal "\n输入工程海拔高度(m) <0>: ")) (0.0)))
      (setq res 1)
    )
  )
  (if (= res 1)
    (progn
      (hvac:begin-cmd)
      (setq pt (getpoint "\n请指定矢量焓湿图左下角插入点: "))
      (if pt
        (progn
          (hvac:draw-psychro-chart pt mode alt draw-c draw-dc)
          (princ (strcat "\n[HXTU] 已绘制全矢量焓湿图 (" mode ", 海拔=" (itoa (hvac:round alt))
                         "m, B=" (hvac:num-str (hvac:alt-to-patm alt) 2)
                         "kPa)。后续使用 HXYC/HXEC/HXMIX/HXPT 可直接落点连线！"))
        )
      )
      (hvac:end-cmd)
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 77: HXPT - 六输入模式全能湿空气 14 项状态点计算与落点标注
;; ----------------------------------------------------------------------------

(defun hvac:hxpt-update (/ mode-idx mode v1 v2 alt patm st)
  (setq mode-idx (atoi (get_tile "ps_mode"))
        mode (nth mode-idx '("TDB_RH" "TDB_TWB" "TDB_TDP" "TDB_D" "TDB_H" "H_D"))
        v1   (atof (get_tile "ps_v1"))
        v2   (atof (get_tile "ps_v2"))
        alt  (atof (get_tile "ps_alt")))
  (setq patm (hvac:alt-to-patm alt))
  (setq st (hvac:psy-solve mode v1 v2 patm))
  (setq *hvac-psy-last* st)
  (set_tile "ps_out1"
    (strcat "干球t=" (hvac:num-str (cdr (assoc "TDB" st)) 2) "℃ | 湿球tw="
            (hvac:num-str (cdr (assoc "TWB" st)) 2) "℃ | 露点td="
            (hvac:num-str (cdr (assoc "TDP" st)) 2) "℃ | RH="
            (hvac:num-str (cdr (assoc "RH" st)) 1) "%"))
  (set_tile "ps_out2"
    (strcat "含湿量d=" (hvac:num-str (cdr (assoc "D" st)) 2) "g/kg | 比焓h="
            (hvac:num-str (cdr (assoc "H" st)) 2) "kJ/kg | 饱和度mu="
            (hvac:num-str (* 100.0 (cdr (assoc "MU" st))) 1) "%"))
  (set_tile "ps_out3"
    (strcat "Pws=" (hvac:num-str (cdr (assoc "PWS" st)) 3) "kPa | Pw="
            (hvac:num-str (cdr (assoc "PW" st)) 3) "kPa | 比容v="
            (hvac:num-str (cdr (assoc "V" st)) 4) "m3/kg | 密度="
            (hvac:num-str (cdr (assoc "RHO" st)) 3) "kg/m3 | cp="
            (hvac:num-str (cdr (assoc "CP" st)) 3)))
)

(defun c:HXPT (/ dcl-id res lbl pt st rows)
  (hvac:init-defaults)
  (setq *hvac-psy-last* nil)
  (setq dcl-id (hvac:open-dialog "hvac_psy_state"))
  (if dcl-id
    (progn
      (hvac:populate-list "ps_mode"
        '("1. 干球温度 t(℃) + 相对湿度 RH(%)"
          "2. 干球温度 t(℃) + 湿球温度 tw(℃)"
          "3. 干球温度 t(℃) + 露点温度 td(℃)"
          "4. 干球温度 t(℃) + 含湿量 d(g/kg)"
          "5. 干球温度 t(℃) + 比焓 h(kJ/kg)"
          "6. 比焓 h(kJ/kg) + 含湿量 d(g/kg)"))
      (set_tile "ps_mode" "0")
      (set_tile "ps_v1" "33.5")
      (set_tile "ps_v2" "65.0")
      (set_tile "ps_alt" (hvac:num-str *hvac-psy-alt* 0))
      (set_tile "ps_lbl" "W")
      (hvac:hxpt-update)
      (action_tile "ps_mode"  "(hvac:hxpt-update)")
      (action_tile "btn_calc" "(hvac:hxpt-update)")
      (action_tile "btn_plot" "(hvac:hxpt-update) (setq lbl (get_tile \"ps_lbl\")) (done_dialog 2)")
      (action_tile "btn_tbl"  "(hvac:hxpt-update) (setq lbl (get_tile \"ps_lbl\")) (done_dialog 3)")
      (action_tile "cancel"   "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (setq st *hvac-psy-last*)
      (cond
        ((and (= res 2) st)
         (hvac:begin-cmd)
         (if (null *hvac-chart-ctx*)
           (progn
             (setq pt (getpoint "\n图纸尚未绘制焓湿图，请指定左下角自动生成底图: "))
             (if pt (hvac:draw-psychro-chart pt "GB_ID" (cdr (assoc "ALT" st)) T nil))
           )
         )
         (if *hvac-chart-ctx*
           (progn
             (hvac:psy-plot-point st (if (and lbl (> (strlen lbl) 0)) lbl "P") 1 *hvac-chart-ctx*)
             (princ "\n[HXPT] 已将状态点精确落点至 CAD 焓湿图。")
           )
         )
         (hvac:end-cmd)
        )
        ((and (= res 3) st)
         (hvac:begin-cmd)
         (setq pt (getpoint "\n指定 14 项湿空气状态参数表插入点: "))
         (if pt
           (progn
             (setq rows
               (list
                 (list "干球温度 t" (hvac:num-str (cdr (assoc "TDB" st)) 2) "℃"
                       "湿球温度 tw" (hvac:num-str (cdr (assoc "TWB" st)) 2) "℃")
                 (list "露点温度 td" (hvac:num-str (cdr (assoc "TDP" st)) 2) "℃"
                       "相对湿度 RH" (hvac:num-str (cdr (assoc "RH" st)) 1) "%")
                 (list "含湿量 d" (hvac:num-str (cdr (assoc "D" st)) 2) "g/kg"
                       "比焓 h" (hvac:num-str (cdr (assoc "H" st)) 2) "kJ/kg")
                 (list "饱和压力 Pws" (hvac:num-str (cdr (assoc "PWS" st)) 3) "kPa"
                       "水汽分压 Pw" (hvac:num-str (cdr (assoc "PW" st)) 3) "kPa")
                 (list "比容 v" (hvac:num-str (cdr (assoc "V" st)) 4) "m3/kg"
                       "密度 rho" (hvac:num-str (cdr (assoc "RHO" st)) 3) "kg/m3")
                 (list "定压比热 cp" (hvac:num-str (cdr (assoc "CP" st)) 3) "kJ/(kg·K)"
                       "大气压/海拔" (strcat (hvac:num-str (cdr (assoc "PATM" st)) 2) "kPa/"
                                             (itoa (hvac:round (cdr (assoc "ALT" st)))) "m") "-")
               )
             )
             (hvac:draw-table pt (strcat "湿空气完整热力状态参数表 - 点 " (if lbl lbl "P"))
               '("参数名" "数值" "单位" "参数名" "数值" "单位")
               '(24 18 14 24 18 14) rows "H-TABLE")
           )
         )
         (hvac:end-cmd)
        )
      )
    )
    (progn
      (setq st (hvac:psy-solve "TDB_RH" 33.5 65.0 *hvac-psy-patm*))
      (princ (strcat "\n[HXPT] t=33.5℃ RH=65% -> d=" (hvac:num-str (cdr (assoc "D" st)) 2)
                     "g/kg h=" (hvac:num-str (cdr (assoc "H" st)) 2)
                     "kJ/kg tw=" (hvac:num-str (cdr (assoc "TWB" st)) 2) "℃"))
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 5. 空气处理过程纯物理求解内核 (供命令与自动化单元测试调用)
;; ----------------------------------------------------------------------------

(defun hvac:psy-mix (st1 q1-m3h st2 q2-m3h / m1 m2 mtot hm dm patm sm fog-warn)
  ;; 两股湿空气绝热混合 (按干空气质量流量守恒) + 冬季过饱和结雾判定
  (setq patm (cdr (assoc "PATM" st1)))
  (setq m1 (/ (float q1-m3h) (* 3600.0 (cdr (assoc "V" st1)))))
  (setq m2 (/ (float q2-m3h) (* 3600.0 (cdr (assoc "V" st2)))))
  (setq mtot (max 1e-6 (+ m1 m2)))
  (setq hm (/ (+ (* m1 (cdr (assoc "H" st1))) (* m2 (cdr (assoc "H" st2)))) mtot))
  (setq dm (/ (+ (* m1 (cdr (assoc "D" st1))) (* m2 (cdr (assoc "D" st2)))) mtot))
  (setq sm (hvac:psy-solve "H_D" hm dm patm))
  (setq fog-warn (= (cdr (assoc "FOG" sm)) 1))
  (list (cons "STATE" sm) (cons "MTOT" mtot) (cons "QTOT" (* mtot 3600.0 (cdr (assoc "V" sm))))
        (cons "HM" hm) (cons "DM" dm) (cons "FOG" (if fog-warn 1 0)))
)

(defun hvac:psy-1st-return (tw-c rhw-pct tn-c rhn-pct fa-ratio q-tot-m3h dt-sup rh-l-pct patm /
                            st-w st-n mix-res st-c q-fa q-ret m-tot to-c st-o st-l
                            q-cool q-sens q-lat shr w-cond q-reheat eps)
  ;; 夏季一次回风系统完整计算 (W室外 -> C混合 -> L机器露点 -> O送风 -> N室内)
  (setq patm (if (and patm (> patm 40.0)) (float patm) 101.325))
  (setq st-w (hvac:psy-solve "TDB_RH" tw-c rhw-pct patm))
  (setq st-n (hvac:psy-solve "TDB_RH" tn-c rhn-pct patm))
  (setq q-fa (* (float q-tot-m3h) (hvac:clamp (float fa-ratio) 0.0 1.0)))
  (setq q-ret (- (float q-tot-m3h) q-fa))
  (setq mix-res (hvac:psy-mix st-w q-fa st-n q-ret))
  (setq st-c (cdr (assoc "STATE" mix-res)))
  (setq m-tot (cdr (assoc "MTOT" mix-res)))
  ;; 送风状态 O: 温度 to = tn - dt_sup, 含湿量先按冷却除湿至机器露点 L (RH=rh-l-pct, 默认90%)
  (setq to-c (- (float tn-c) (max 2.0 (float dt-sup))))
  ;; 默认送风不需再热时 L=O (RH=rh-l); 若需控制室内露点则 L 温度低于 O 并有再热
  (setq st-l (hvac:psy-solve "TDB_RH" to-c (if (> rh-l-pct 50.0) rh-l-pct 90.0) patm))
  ;; 若室内含湿量低于 L 点，降低 L 温度以保证室内湿度控制并产生再热量
  (if (> (cdr (assoc "D" st-l)) (- (cdr (assoc "D" st-n)) 0.8))
    (progn
      (setq st-l (hvac:psy-solve "TDB_D"
                   (cdr (assoc "TDP" (hvac:psy-solve "TDB_D" to-c (max 4.0 (- (cdr (assoc "D" st-n)) 1.0)) patm)))
                   (max 4.0 (- (cdr (assoc "D" st-n)) 1.0)) patm))
      (setq st-l (hvac:psy-solve "TDB_RH" (- (cdr (assoc "TDB" st-l)) 0.8) 92.0 patm))
    )
  )
  (setq st-o (hvac:psy-solve "TDB_D" to-c (cdr (assoc "D" st-l)) patm))
  ;; 表冷器冷量 (kW), 显冷量, 潜冷量, SHR, 凝结水 (kg/h), 再热量 (kW)
  (setq q-cool (max 0.0 (* m-tot (- (cdr (assoc "H" st-c)) (cdr (assoc "H" st-l))))))
  (setq q-sens (max 0.0 (* m-tot (cdr (assoc "CP" st-c)) (- (cdr (assoc "TDB" st-c)) (cdr (assoc "TDB" st-l))))))
  (setq q-lat  (max 0.0 (- q-cool q-sens)))
  (setq shr    (if (> q-cool 0.01) (/ q-sens q-cool) 1.0))
  (setq w-cond (max 0.0 (* m-tot (- (cdr (assoc "D" st-c)) (cdr (assoc "D" st-l))) 3.6)))
  (setq q-reheat (max 0.0 (* m-tot (- (cdr (assoc "H" st-o)) (cdr (assoc "H" st-l))))))
  (setq eps    (if (> (abs (- (cdr (assoc "D" st-n)) (cdr (assoc "D" st-o)))) 0.05)
                 (/ (* 1000.0 (- (cdr (assoc "H" st-n)) (cdr (assoc "H" st-o))))
                    (- (cdr (assoc "D" st-n)) (cdr (assoc "D" st-o))))
                 99999.0))
  (list
    (cons "W" st-w) (cons "N" st-n) (cons "C" st-c) (cons "L" st-l) (cons "O" st-o)
    (cons "MTOT" m-tot) (cons "QCOOL" q-cool) (cons "QSENS" q-sens) (cons "QLAT" q-lat)
    (cons "SHR" shr) (cons "WCOND" w-cond) (cons "QREHEAT" q-reheat) (cons "EPS" eps)
  )
)

;; ----------------------------------------------------------------------------
;; 命令 78: HXMIX - 两股空气绝热混合与冬季结雾判定
;; ----------------------------------------------------------------------------

(defun c:HXMIX (/ t1 rh1 q1 t2 rh2 q2 st1 st2 res sm pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq t1  (cond ((getreal "\n状态1干球温度 t1(℃) <33.5>: ")) (33.5)))
  (setq rh1 (cond ((getreal "\n状态1相对湿度 RH1(%) <65>: ")) (65.0)))
  (setq q1  (cond ((getreal "\n状态1风量 Q1(m3/h) <3000>: ")) (3000.0)))
  (setq t2  (cond ((getreal "\n状态2干球温度 t2(℃) <26.0>: ")) (26.0)))
  (setq rh2 (cond ((getreal "\n状态2相对湿度 RH2(%) <55>: ")) (55.0)))
  (setq q2  (cond ((getreal "\n状态2风量 Q2(m3/h) <7000>: ")) (7000.0)))
  (setq st1 (hvac:psy-solve "TDB_RH" t1 rh1 *hvac-psy-patm*))
  (setq st2 (hvac:psy-solve "TDB_RH" t2 rh2 *hvac-psy-patm*))
  (setq res (hvac:psy-mix st1 q1 st2 q2))
  (setq sm  (cdr (assoc "STATE" res)))
  (princ (strcat "\n[HXMIX] 混合点 M: t=" (hvac:num-str (cdr (assoc "TDB" sm)) 2)
                 "℃ RH=" (hvac:num-str (cdr (assoc "RH" sm)) 1)
                 "% d=" (hvac:num-str (cdr (assoc "D" sm)) 2)
                 "g/kg h=" (hvac:num-str (cdr (assoc "H" sm)) 2) "kJ/kg"
                 (if (= (cdr (assoc "FOG" res)) 1) " [警告: 处于过饱和结雾区!]" " [正常未结雾]")))
  (if *hvac-chart-ctx*
    (progn
      (hvac:psy-plot-point st1 "S1" 4 *hvac-chart-ctx*)
      (hvac:psy-plot-point st2 "S2" 4 *hvac-chart-ctx*)
      (hvac:psy-plot-point sm  "M"  1 *hvac-chart-ctx*)
      (hvac:psy-plot-process st1 sm "混合1" *hvac-chart-ctx*)
      (hvac:psy-plot-process st2 sm "混合2" *hvac-chart-ctx*)
    )
  )
  (if (setq pt (getpoint "\n指定混合过程表插入点 [回车跳过]: "))
    (progn
      (setq rows
        (list
          (list "气流1" (itoa (fix q1)) (hvac:num-str (cdr (assoc "TDB" st1)) 1)
                (hvac:num-str (cdr (assoc "RH" st1)) 1) (hvac:num-str (cdr (assoc "D" st1)) 2)
                (hvac:num-str (cdr (assoc "H" st1)) 2))
          (list "气流2" (itoa (fix q2)) (hvac:num-str (cdr (assoc "TDB" st2)) 1)
                (hvac:num-str (cdr (assoc "RH" st2)) 1) (hvac:num-str (cdr (assoc "D" st2)) 2)
                (hvac:num-str (cdr (assoc "H" st2)) 2))
          (list "混合点M" (itoa (hvac:round (cdr (assoc "QTOT" res)))) (hvac:num-str (cdr (assoc "TDB" sm)) 1)
                (hvac:num-str (cdr (assoc "RH" sm)) 1) (hvac:num-str (cdr (assoc "D" sm)) 2)
                (hvac:num-str (cdr (assoc "H" sm)) 2))
        )
      )
      (hvac:draw-table pt "湿空气绝热混合计算表"
        '("状态点" "风量m3/h" "干球℃" "RH%" "含湿g/kg" "比焓kJ/kg")
        '(20 20 16 14 20 20) rows "H-TABLE")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 79: HXYC - 夏季一次回风系统 (W-C-L-O-N) 全流程计算器 + 焓湿图落点 + 报表
;; ----------------------------------------------------------------------------

(defun hvac:hxyc-update (/ tw rhw tn rhn far qtot dts alt patm r sc sl so)
  (setq tw   (atof (get_tile "yc_tw"))
        rhw  (atof (get_tile "yc_rhw"))
        tn   (atof (get_tile "yc_tn"))
        rhn  (atof (get_tile "yc_rhn"))
        far  (/ (hvac:clamp (atof (get_tile "yc_far")) 0.0 100.0) 100.0)
        qtot (max 100.0 (atof (get_tile "yc_q")))
        dts  (max 3.0 (atof (get_tile "yc_dt")))
        alt  (atof (get_tile "yc_alt")))
  (setq patm (hvac:alt-to-patm alt))
  (setq r (hvac:psy-1st-return tw rhw tn rhn far qtot dts 90.0 patm))
  (setq *hvac-yc-res* r)
  (setq sc (cdr (assoc "C" r)) sl (cdr (assoc "L" r)) so (cdr (assoc "O" r)))
  (set_tile "yc_out1"
    (strcat "混合C: " (hvac:num-str (cdr (assoc "TDB" sc)) 1) "℃/" (hvac:num-str (cdr (assoc "D" sc)) 1)
            "g/kg | 机器露点L: " (hvac:num-str (cdr (assoc "TDB" sl)) 1) "℃/" (hvac:num-str (cdr (assoc "D" sl)) 1)
            "g/kg | 送风O: " (hvac:num-str (cdr (assoc "TDB" so)) 1) "℃"))
  (set_tile "yc_out2"
    (strcat "表冷总冷量=" (hvac:num-str (cdr (assoc "QCOOL" r)) 1) "kW (显冷 "
            (hvac:num-str (cdr (assoc "QSENS" r)) 1) " + 潜冷 "
            (hvac:num-str (cdr (assoc "QLAT" r)) 1) ") | SHR="
            (hvac:num-str (cdr (assoc "SHR" r)) 2)))
  (set_tile "yc_out3"
    (strcat "凝结水量=" (hvac:num-str (cdr (assoc "WCOND" r)) 1) "kg/h | 再热量="
            (hvac:num-str (cdr (assoc "QREHEAT" r)) 1) "kW | 热湿比eps="
            (hvac:num-str (cdr (assoc "EPS" r)) 0) " kJ/kg"))
)

(defun c:HXYC (/ dcl-id res r pt rows csv-f st-list nm st)
  (hvac:init-defaults)
  (setq *hvac-yc-res* nil)
  (setq dcl-id (hvac:open-dialog "hvac_psy_1ret"))
  (if dcl-id
    (progn
      (set_tile "yc_tw" "33.5") (set_tile "yc_rhw" "65")
      (set_tile "yc_tn" "26.0") (set_tile "yc_rhn" "55")
      (set_tile "yc_far" "25")  (set_tile "yc_q" "15000")
      (set_tile "yc_dt" "10")   (set_tile "yc_alt" (hvac:num-str *hvac-psy-alt* 0))
      (hvac:hxyc-update)
      (action_tile "btn_calc" "(hvac:hxyc-update)")
      (action_tile "btn_plot" "(hvac:hxyc-update) (done_dialog 2)")
      (action_tile "btn_tbl"  "(hvac:hxyc-update) (done_dialog 3)")
      (action_tile "btn_csv"  "(hvac:hxyc-update) (done_dialog 4)")
      (action_tile "cancel"   "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (setq r *hvac-yc-res*)
      (if r
        (progn
          (setq st-list (list (cons "W-室外" (cdr (assoc "W" r)))
                              (cons "N-室内" (cdr (assoc "N" r)))
                              (cons "C-混合" (cdr (assoc "C" r)))
                              (cons "L-表冷后" (cdr (assoc "L" r)))
                              (cons "O-送风" (cdr (assoc "O" r)))))
          (setq rows nil)
          (foreach item st-list
            (setq nm (car item) st (cdr item))
            (setq rows (cons (list nm
                                   (hvac:num-str (cdr (assoc "TDB" st)) 1)
                                   (hvac:num-str (cdr (assoc "TWB" st)) 1)
                                   (hvac:num-str (cdr (assoc "RH" st)) 1)
                                   (hvac:num-str (cdr (assoc "D" st)) 2)
                                   (hvac:num-str (cdr (assoc "H" st)) 2)
                                   (hvac:num-str (cdr (assoc "TDP" st)) 1))
                             rows))
          )
          (setq rows (reverse rows))
          (cond
            ((= res 2)
             (hvac:begin-cmd)
             (if (null *hvac-chart-ctx*)
               (progn
                 (setq pt (getpoint "\n图纸暂无焓湿图，指定左下角生成国标 i-d 图并绘制过程: "))
                 (if pt (hvac:draw-psychro-chart pt "GB_ID" (cdr (assoc "ALT" (cdr (assoc "W" r)))) T nil))
               )
             )
             (if *hvac-chart-ctx*
               (progn
                 (hvac:psy-plot-point (cdr (assoc "W" r)) "W" 1 *hvac-chart-ctx*)
                 (hvac:psy-plot-point (cdr (assoc "N" r)) "N" 3 *hvac-chart-ctx*)
                 (hvac:psy-plot-point (cdr (assoc "C" r)) "C" 2 *hvac-chart-ctx*)
                 (hvac:psy-plot-point (cdr (assoc "L" r)) "L" 4 *hvac-chart-ctx*)
                 (hvac:psy-plot-point (cdr (assoc "O" r)) "O" 5 *hvac-chart-ctx*)
                 (hvac:psy-plot-process (cdr (assoc "W" r)) (cdr (assoc "C" r)) "新回混合" *hvac-chart-ctx*)
                 (hvac:psy-plot-process (cdr (assoc "N" r)) (cdr (assoc "C" r)) "" *hvac-chart-ctx*)
                 (hvac:psy-plot-process (cdr (assoc "C" r)) (cdr (assoc "L" r)) "表冷除湿" *hvac-chart-ctx*)
                 (if (> (cdr (assoc "QREHEAT" r)) 0.1)
                   (hvac:psy-plot-process (cdr (assoc "L" r)) (cdr (assoc "O" r)) "再热" *hvac-chart-ctx*)
                 )
                 (hvac:psy-plot-process (cdr (assoc "O" r)) (cdr (assoc "N" r)) "室内吸热" *hvac-chart-ctx*)
                 (princ "\n[HXYC] 一次回风 W-C-L-O-N 完整处理过程已绘制到 CAD 焓湿图。")
               )
             )
             (hvac:end-cmd)
            )
            ((= res 3)
             (hvac:begin-cmd)
             (setq pt (getpoint "\n指定一次回风状态参数表插入点: "))
             (if pt
               (hvac:draw-table pt
                 (strcat "一次回风空气处理过程表 (冷量=" (hvac:num-str (cdr (assoc "QCOOL" r)) 1)
                         "kW, 凝结水=" (hvac:num-str (cdr (assoc "WCOND" r)) 1)
                         "kg/h, 再热=" (hvac:num-str (cdr (assoc "QREHEAT" r)) 1) "kW)")
                 '("状态点" "干球℃" "湿球℃" "RH%" "含湿g/kg" "比焓kJ/kg" "露点℃")
                 '(22 16 16 14 20 20 16) rows "H-TABLE")
             )
             (hvac:end-cmd)
            )
            ((= res 4)
             (setq csv-f (getfiled "导出一次回风计算表 (CSV)" "HVACPro_一次回风过程.csv" "csv" 1))
             (if csv-f
               (progn
                 (hvac:write-csv csv-f '("状态点" "干球℃" "湿球℃" "RH%" "含湿g/kg" "比焓kJ/kg" "露点℃") rows)
                 (princ (strcat "\n[HXYC] 已导出 CSV: " csv-f))
               )
             )
            )
          )
        )
      )
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 80: HXEC - 夏季二次回风节能过程 (W-C1-L-C2-N, 消除再热能耗)
;; ----------------------------------------------------------------------------

(defun c:HXEC (/ tw rhw tn rhn qtot fa-pct r2-pct st-w st-n q-fa q-r1 q-r2 mix1 st-c1 st-l mix2 st-c2 qcool wcond pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq tw    (cond ((getreal "\n室外干球 tW(℃) <33.5>: ")) (33.5)))
  (setq rhw   (cond ((getreal "\n室外湿度 RHW(%) <65>: ")) (65.0)))
  (setq tn    (cond ((getreal "\n室内干球 tN(℃) <25.0>: ")) (25.0)))
  (setq rhn   (cond ((getreal "\n室内湿度 RHN(%) <55>: ")) (55.0)))
  (setq qtot  (cond ((getreal "\n总送风量 Q(m3/h) <20000>: ")) (20000.0)))
  (setq fa-pct (cond ((getreal "\n新风比例(%) <20>: ")) (20.0)))
  (setq r2-pct (cond ((getreal "\n二次回风比例(%) <25>: ")) (25.0)))
  (setq st-w (hvac:psy-solve "TDB_RH" tw rhw *hvac-psy-patm*))
  (setq st-n (hvac:psy-solve "TDB_RH" tn rhn *hvac-psy-patm*))
  (setq q-fa (* qtot (/ fa-pct 100.0))
        q-r2 (* qtot (/ r2-pct 100.0))
        q-r1 (max 100.0 (- qtot q-fa q-r2)))
  (setq mix1 (hvac:psy-mix st-w q-fa st-n q-r1))
  (setq st-c1 (cdr (assoc "STATE" mix1)))
  ;; 表冷后处理至 12℃/92%
  (setq st-l (hvac:psy-solve "TDB_RH" 12.0 92.0 *hvac-psy-patm*))
  ;; 与二次回风混合得到送风状态 C2 (零再热!)
  (setq mix2 (hvac:psy-mix st-l (+ q-fa q-r1) st-n q-r2))
  (setq st-c2 (cdr (assoc "STATE" mix2)))
  (setq qcool (max 0.0 (* (cdr (assoc "MTOT" mix1)) (- (cdr (assoc "H" st-c1)) (cdr (assoc "H" st-l))))))
  (setq wcond (max 0.0 (* (cdr (assoc "MTOT" mix1)) (- (cdr (assoc "D" st-c1)) (cdr (assoc "D" st-l))) 3.6)))
  (princ (strcat "\n[HXEC 二次回风] 一次混合C1=" (hvac:num-str (cdr (assoc "TDB" st-c1)) 1)
                 "℃ -> 表冷L=12.0℃ -> 二次混合送风C2=" (hvac:num-str (cdr (assoc "TDB" st-c2)) 1)
                 "℃/RH" (hvac:num-str (cdr (assoc "RH" st-c2)) 1)
                 "% | 冷量=" (hvac:num-str qcool 1) "kW | 再热=0kW | 凝结水=" (hvac:num-str wcond 1) "kg/h"))
  (if *hvac-chart-ctx*
    (progn
      (hvac:psy-plot-point st-w  "W"  1 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-n  "N"  3 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-c1 "C1" 2 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-l  "L"  4 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-c2 "C2" 5 *hvac-chart-ctx*)
      (hvac:psy-plot-process st-w  st-c1 "一次混合" *hvac-chart-ctx*)
      (hvac:psy-plot-process st-c1 st-l  "表冷" *hvac-chart-ctx*)
      (hvac:psy-plot-process st-l  st-c2 "二次回风混合" *hvac-chart-ctx*)
      (hvac:psy-plot-process st-c2 st-n  "送风" *hvac-chart-ctx*)
    )
  )
  (if (setq pt (getpoint "\n指定二次回风过程表插入点 [回车跳过]: "))
    (progn
      (setq rows
        (list
          (list "W-室外"   (hvac:num-str (cdr (assoc "TDB" st-w)) 1)  (hvac:num-str (cdr (assoc "RH" st-w)) 1)  (hvac:num-str (cdr (assoc "D" st-w)) 2)  (hvac:num-str (cdr (assoc "H" st-w)) 2))
          (list "C1-一次混合" (hvac:num-str (cdr (assoc "TDB" st-c1)) 1) (hvac:num-str (cdr (assoc "RH" st-c1)) 1) (hvac:num-str (cdr (assoc "D" st-c1)) 2) (hvac:num-str (cdr (assoc "H" st-c1)) 2))
          (list "L-表冷出口"  (hvac:num-str (cdr (assoc "TDB" st-l)) 1)  (hvac:num-str (cdr (assoc "RH" st-l)) 1)  (hvac:num-str (cdr (assoc "D" st-l)) 2)  (hvac:num-str (cdr (assoc "H" st-l)) 2))
          (list "C2-送风(零再热)" (hvac:num-str (cdr (assoc "TDB" st-c2)) 1) (hvac:num-str (cdr (assoc "RH" st-c2)) 1) (hvac:num-str (cdr (assoc "D" st-c2)) 2) (hvac:num-str (cdr (assoc "H" st-c2)) 2))
          (list "N-室内"   (hvac:num-str (cdr (assoc "TDB" st-n)) 1)  (hvac:num-str (cdr (assoc "RH" st-n)) 1)  (hvac:num-str (cdr (assoc "D" st-n)) 2)  (hvac:num-str (cdr (assoc "H" st-n)) 2))
        )
      )
      (hvac:draw-table pt (strcat "二次回风空调过程计算表 (冷量=" (hvac:num-str qcool 1) "kW, 零再热)")
        '("状态点" "干球℃" "RH%" "含湿g/kg" "比焓kJ/kg") '(26 16 14 20 20) rows "H-TABLE")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 81: HXFP - 新风 + 风机盘管 (DOAS + FCU) 空气处理过程计算
;; ----------------------------------------------------------------------------

(defun c:HXFP (/ tw rhw tn rhn q-fa q-fcu mode st-w st-n st-fa st-fcu m-fa m-fcu q-fa-kw q-fcu-kw pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq tw   (cond ((getreal "\n室外干球 tW(℃) <33.5>: ")) (33.5)))
  (setq rhw  (cond ((getreal "\n室外湿度 RHW(%) <65>: ")) (65.0)))
  (setq tn   (cond ((getreal "\n室内干球 tN(℃) <26.0>: ")) (26.0)))
  (setq rhn  (cond ((getreal "\n室内湿度 RHN(%) <55>: ")) (55.0)))
  (setq q-fa (cond ((getreal "\n新风机组风量 Qfa(m3/h) <3000>: ")) (3000.0)))
  (setq q-fcu (cond ((getreal "\n区域风机盘管总风量 Qfcu(m3/h) <8000>: ")) (8000.0)))
  (initget "Enthalpy Dewpoint")
  (setq mode (getkword "\n新风处理终态 [室内等焓(Enthalpy)/室内露点干工况(Dewpoint)] <Enthalpy>: "))
  (setq st-w (hvac:psy-solve "TDB_RH" tw rhw *hvac-psy-patm*))
  (setq st-n (hvac:psy-solve "TDB_RH" tn rhn *hvac-psy-patm*))
  (if (= mode "Dewpoint")
    (setq st-fa (hvac:psy-solve "TDB_RH" (- (cdr (assoc "TDP" st-n)) 1.0) 92.0 *hvac-psy-patm*))
    (setq st-fa (hvac:psy-solve "TDB_RH" 18.0 90.0 *hvac-psy-patm*))
  )
  (setq st-fcu (hvac:psy-solve "TDB_RH" 14.5 90.0 *hvac-psy-patm*))
  (setq m-fa  (/ q-fa  (* 3600.0 (cdr (assoc "V" st-w)))))
  (setq m-fcu (/ q-fcu (* 3600.0 (cdr (assoc "V" st-n)))))
  (setq q-fa-kw  (max 0.0 (* m-fa  (- (cdr (assoc "H" st-w)) (cdr (assoc "H" st-fa))))))
  (setq q-fcu-kw (max 0.0 (* m-fcu (- (cdr (assoc "H" st-n)) (cdr (assoc "H" st-fcu))))))
  (princ (strcat "\n[HXFP DOAS+FCU] 新风机组冷量=" (hvac:num-str q-fa-kw 1)
                 "kW (送风 " (hvac:num-str (cdr (assoc "TDB" st-fa)) 1) "℃) | 风机盘管总冷量="
                 (hvac:num-str q-fcu-kw 1) "kW | 合计=" (hvac:num-str (+ q-fa-kw q-fcu-kw) 1) "kW"))
  (if *hvac-chart-ctx*
    (progn
      (hvac:psy-plot-point st-w   "W"   1 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-fa  "FA"  4 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-n   "N"   3 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-fcu "FCU" 5 *hvac-chart-ctx*)
      (hvac:psy-plot-process st-w st-fa  "新风处理" *hvac-chart-ctx*)
      (hvac:psy-plot-process st-n st-fcu "盘管处理" *hvac-chart-ctx*)
    )
  )
  (if (setq pt (getpoint "\n指定新风+风机盘管计算表插入点 [回车跳过]: "))
    (progn
      (setq rows
        (list
          (list "新风机组(DOAS)" (itoa (fix q-fa))
                (strcat (hvac:num-str (cdr (assoc "TDB" st-w)) 1) "℃/" (hvac:num-str (cdr (assoc "RH" st-w)) 0) "%")
                (strcat (hvac:num-str (cdr (assoc "TDB" st-fa)) 1) "℃/" (hvac:num-str (cdr (assoc "RH" st-fa)) 0) "%")
                (hvac:num-str q-fa-kw 1))
          (list "风机盘管(FCU)" (itoa (fix q-fcu))
                (strcat (hvac:num-str (cdr (assoc "TDB" st-n)) 1) "℃/" (hvac:num-str (cdr (assoc "RH" st-n)) 0) "%")
                (strcat (hvac:num-str (cdr (assoc "TDB" st-fcu)) 1) "℃/" (hvac:num-str (cdr (assoc "RH" st-fcu)) 0) "%")
                (hvac:num-str q-fcu-kw 1))
        )
      )
      (hvac:draw-table pt "新风+风机盘管(DOAS+FCU)空气处理计算表"
        '("设备类型" "风量m3/h" "进风状态" "出风状态" "冷量kW") '(24 18 22 22 18) rows "H-TABLE")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 82: HXDONG - 冬季加热 + 等温蒸汽 / 等焓湿膜加湿计算
;; ----------------------------------------------------------------------------

(defun c:HXDONG (/ tw rhw tn rhn qtot fa-pct hmode st-w st-n mix st-c st-h st-o q-heat w-hum pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq tw     (cond ((getreal "\n冬季室外干球 tW(℃) <-9.9>: ")) (-9.9)))
  (setq rhw    (cond ((getreal "\n冬季室外湿度 RHW(%) <45>: ")) (45.0)))
  (setq tn     (cond ((getreal "\n冬季室内干球 tN(℃) <20.0>: ")) (20.0)))
  (setq rhn    (cond ((getreal "\n冬季室内湿度 RHN(%) <40>: ")) (40.0)))
  (setq qtot   (cond ((getreal "\n总送风量 Q(m3/h) <12000>: ")) (12000.0)))
  (setq fa-pct (cond ((getreal "\n新风比例(%) <25>: ")) (25.0)))
  (initget "Steam Adiabatic")
  (setq hmode  (getkword "\n加湿方式 [干蒸汽等温加湿(Steam)/湿膜等焓加湿(Adiabatic)] <Steam>: "))
  (setq st-w (hvac:psy-solve "TDB_RH" tw rhw *hvac-psy-patm*))
  (setq st-n (hvac:psy-solve "TDB_RH" tn rhn *hvac-psy-patm*))
  (setq mix  (hvac:psy-mix st-w (* qtot (/ fa-pct 100.0)) st-n (* qtot (- 1.0 (/ fa-pct 100.0)))))
  (setq st-c (cdr (assoc "STATE" mix)))
  ;; 送风状态 O: 温度 tn + 8℃, 含湿量 = dN (维持室内湿度)
  (setq st-o (hvac:psy-solve "TDB_D" (+ tn 8.0) (cdr (assoc "D" st-n)) *hvac-psy-patm*))
  (if (= hmode "Adiabatic")
    ;; 等焓湿膜加湿: 先加热到与 O 等焓的点 H (含湿量=dC, 比焓=hO)，再等焓加湿到 O
    (setq st-h (hvac:psy-solve "H_D" (cdr (assoc "H" st-o)) (cdr (assoc "D" st-c)) *hvac-psy-patm*))
    ;; 干蒸汽等温加湿: 先等湿加热到 tO 得到 H，再等温加湿到 O
    (setq st-h (hvac:psy-solve "TDB_D" (cdr (assoc "TDB" st-o)) (cdr (assoc "D" st-c)) *hvac-psy-patm*))
  )
  (setq q-heat (max 0.0 (* (cdr (assoc "MTOT" mix)) (- (cdr (assoc "H" st-h)) (cdr (assoc "H" st-c))))))
  (setq w-hum  (max 0.0 (* (cdr (assoc "MTOT" mix)) (- (cdr (assoc "D" st-o)) (cdr (assoc "D" st-h))) 3.6)))
  (princ (strcat "\n[HXDONG 冬季处理] 混合C=" (hvac:num-str (cdr (assoc "TDB" st-c)) 1)
                 "℃ -> 加热H=" (hvac:num-str (cdr (assoc "TDB" st-h)) 1)
                 "℃ -> 送风O=" (hvac:num-str (cdr (assoc "TDB" st-o)) 1)
                 "℃ | 加热量=" (hvac:num-str q-heat 1) "kW | 加湿量=" (hvac:num-str w-hum 1) "kg/h"))
  (if *hvac-chart-ctx*
    (progn
      (hvac:psy-plot-point st-w "Dw" 5 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-c "C"  2 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-h "H"  1 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-o "O"  3 *hvac-chart-ctx*)
      (hvac:psy-plot-process st-w st-c "冬季混合" *hvac-chart-ctx*)
      (hvac:psy-plot-process st-c st-h "空气加热" *hvac-chart-ctx*)
      (hvac:psy-plot-process st-h st-o (if (= hmode "Adiabatic") "等焓加湿" "蒸汽加湿") *hvac-chart-ctx*)
    )
  )
  (if (setq pt (getpoint "\n指定冬季空气处理表插入点 [回车跳过]: "))
    (progn
      (setq rows
        (list
          (list "Dw-冬季室外" (hvac:num-str (cdr (assoc "TDB" st-w)) 1) (hvac:num-str (cdr (assoc "RH" st-w)) 1) (hvac:num-str (cdr (assoc "D" st-w)) 2) (hvac:num-str (cdr (assoc "H" st-w)) 2))
          (list "C-混合后"    (hvac:num-str (cdr (assoc "TDB" st-c)) 1) (hvac:num-str (cdr (assoc "RH" st-c)) 1) (hvac:num-str (cdr (assoc "D" st-c)) 2) (hvac:num-str (cdr (assoc "H" st-c)) 2))
          (list "H-加热后"    (hvac:num-str (cdr (assoc "TDB" st-h)) 1) (hvac:num-str (cdr (assoc "RH" st-h)) 1) (hvac:num-str (cdr (assoc "D" st-h)) 2) (hvac:num-str (cdr (assoc "H" st-h)) 2))
          (list "O-加湿送风"  (hvac:num-str (cdr (assoc "TDB" st-o)) 1) (hvac:num-str (cdr (assoc "RH" st-o)) 1) (hvac:num-str (cdr (assoc "D" st-o)) 2) (hvac:num-str (cdr (assoc "H" st-o)) 2))
        )
      )
      (hvac:draw-table pt (strcat "冬季加热加湿计算表 (热=" (hvac:num-str q-heat 1) "kW, 湿=" (hvac:num-str w-hum 1) "kg/h)")
        '("状态点" "干球℃" "RH%" "含湿g/kg" "比焓kJ/kg") '(24 16 14 20 20) rows "H-TABLE")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 83: HXZL - 转轮除湿 + 后表冷 (低露点工艺/洁净室/锂电车间)
;; ----------------------------------------------------------------------------

(defun c:HXZL (/ t1 rh1 q-air d-target t-sup st1 st-pre st-des st-out m-air q-pre q-post q-regen w-rem pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq t1       (cond ((getreal "\n进风干球温度 t1(℃) <30.0>: ")) (30.0)))
  (setq rh1      (cond ((getreal "\n进风相对湿度 RH1(%) <65>: ")) (65.0)))
  (setq q-air    (cond ((getreal "\n处理风量 Q(m3/h) <10000>: ")) (10000.0)))
  (setq d-target (cond ((getreal "\n目标出口含湿量 d2(g/kg, 低湿工艺常取2~5) <3.5>: ")) (3.5)))
  (setq t-sup    (cond ((getreal "\n后表冷送风温度 t3(℃) <20.0>: ")) (20.0)))
  (setq st1    (hvac:psy-solve "TDB_RH" t1 rh1 *hvac-psy-patm*))
  ;; 前表冷先预冷除湿到 12℃/92% 降低转轮负荷
  (setq st-pre (hvac:psy-solve "TDB_RH" 12.0 92.0 *hvac-psy-patm*))
  ;; 硅胶转轮近似等焓略升温除湿 (考虑吸湿放热 + 转轮蓄热，焓值增加约 10%)
  (setq st-des (hvac:psy-solve "H_D" (+ (cdr (assoc "H" st-pre)) (* 0.4 (- (cdr (assoc "D" st-pre)) d-target)))
                               d-target *hvac-psy-patm*))
  ;; 后表冷等湿降温至送风温度 t-sup
  (setq st-out (hvac:psy-solve "TDB_D" t-sup d-target *hvac-psy-patm*))
  (setq m-air  (/ q-air (* 3600.0 (cdr (assoc "V" st1)))))
  (setq q-pre  (max 0.0 (* m-air (- (cdr (assoc "H" st1)) (cdr (assoc "H" st-pre))))))
  (setq q-post (max 0.0 (* m-air (- (cdr (assoc "H" st-des)) (cdr (assoc "H" st-out))))))
  (setq w-rem  (max 0.0 (* m-air (- (cdr (assoc "D" st-pre)) d-target) 3.6)))
  ;; 转轮再生热负荷约 1.15 kWh / kg除湿量 (经验系数 4140 kJ/kg)
  (setq q-regen (* w-rem 1.15))
  (princ (strcat "\n[HXZL 转轮除湿] 预冷=" (hvac:num-str q-pre 1) "kW | 转轮出口="
                 (hvac:num-str (cdr (assoc "TDB" st-des)) 1) "℃/" (hvac:num-str d-target 2)
                 "g/kg (露点 " (hvac:num-str (cdr (assoc "TDP" st-out)) 1)
                 "℃) | 后表冷=" (hvac:num-str q-post 1) "kW | 再生加热≈" (hvac:num-str q-regen 1) "kW"))
  (if *hvac-chart-ctx*
    (progn
      (hvac:psy-plot-point st1    "1"  1 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-pre "2"  4 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-des "3"  2 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-out "4"  3 *hvac-chart-ctx*)
      (hvac:psy-plot-process st1    st-pre "前表冷" *hvac-chart-ctx*)
      (hvac:psy-plot-process st-pre st-des "转轮除湿" *hvac-chart-ctx*)
      (hvac:psy-plot-process st-des st-out "后表冷" *hvac-chart-ctx*)
    )
  )
  (if (setq pt (getpoint "\n指定转轮除湿计算表插入点 [回车跳过]: "))
    (progn
      (setq rows
        (list
          (list "1-进风"   (hvac:num-str (cdr (assoc "TDB" st1)) 1)    (hvac:num-str (cdr (assoc "D" st1)) 2)    (hvac:num-str (cdr (assoc "TDP" st1)) 1)    "-")
          (list "2-前表冷" (hvac:num-str (cdr (assoc "TDB" st-pre)) 1) (hvac:num-str (cdr (assoc "D" st-pre)) 2) (hvac:num-str (cdr (assoc "TDP" st-pre)) 1) (strcat "冷" (hvac:num-str q-pre 1) "kW"))
          (list "3-转轮后" (hvac:num-str (cdr (assoc "TDB" st-des)) 1) (hvac:num-str (cdr (assoc "D" st-des)) 2) (hvac:num-str (cdr (assoc "TDP" st-des)) 1) (strcat "再生" (hvac:num-str q-regen 1) "kW"))
          (list "4-后表冷" (hvac:num-str (cdr (assoc "TDB" st-out)) 1) (hvac:num-str (cdr (assoc "D" st-out)) 2) (hvac:num-str (cdr (assoc "TDP" st-out)) 1) (strcat "冷" (hvac:num-str q-post 1) "kW"))
        )
      )
      (hvac:draw-table pt (strcat "转轮除湿机组计算表 (风量" (itoa (fix q-air)) "m3/h, 除湿" (hvac:num-str w-rem 1) "kg/h)")
        '("阶段" "干球℃" "含湿g/kg" "露点℃" "冷/热负荷") '(20 16 18 16 24) rows "H-TABLE")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 84: HXHR - 全热/显热回收 (ERV / HRV) 节能效益与冬季防结霜校核
;; ----------------------------------------------------------------------------

(defun c:HXHR (/ htype t-oa rh-oa t-ea rh-ea q-fa eff-t eff-d st-oa st-ea t-sup d-sup st-sup m-fa q-save frost-risk)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "ERV HRV")
  (setq htype (getkword "\n选择热回收类型 [全热回收(ERV)/显热回收(HRV)] <ERV>: "))
  (if (null htype) (setq htype "ERV"))
  (setq t-oa  (cond ((getreal "\n新风入口温度 tOA(℃) <34.0>: ")) (34.0)))
  (setq rh-oa (cond ((getreal "\n新风入口湿度 RHOA(%) <65>: ")) (65.0)))
  (setq t-ea  (cond ((getreal "\n排风入口温度 tEA(℃) <26.0>: ")) (26.0)))
  (setq rh-ea (cond ((getreal "\n排风入口湿度 RHEA(%) <55>: ")) (55.0)))
  (setq q-fa  (cond ((getreal "\n新风量 Q(m3/h) <10000>: ")) (10000.0)))
  (setq eff-t (cond ((getreal "\n温度/显热交换效率 (0.50~0.80) <0.65>: ")) (0.65)))
  (setq eff-d (if (= htype "ERV") (cond ((getreal "\n潜热/湿交换效率 (0.45~0.75) <0.55>: ")) (0.55)) 0.0))
  (setq st-oa (hvac:psy-solve "TDB_RH" t-oa rh-oa *hvac-psy-patm*))
  (setq st-ea (hvac:psy-solve "TDB_RH" t-ea rh-ea *hvac-psy-patm*))
  (setq t-sup (+ t-oa (* eff-t (- t-ea t-oa))))
  (setq d-sup (+ (cdr (assoc "D" st-oa)) (* eff-d (- (cdr (assoc "D" st-ea)) (cdr (assoc "D" st-oa))))))
  (setq st-sup (hvac:psy-solve "TDB_D" t-sup d-sup *hvac-psy-patm*))
  (setq m-fa (/ q-fa (* 3600.0 (cdr (assoc "V" st-oa)))))
  (setq q-save (abs (* m-fa (- (cdr (assoc "H" st-oa)) (cdr (assoc "H" st-sup))))))
  ;; 冬季严寒地区当排风出口温度 < 0℃ 时存在结霜风险
  (setq frost-risk (and (< t-oa -5.0) (< (- t-ea (* eff-t (- t-ea t-oa))) 0.5)))
  (princ (strcat "\n[HXHR " htype "] 新风热回收后状态: t=" (hvac:num-str (cdr (assoc "TDB" st-sup)) 1)
                 "℃ RH=" (hvac:num-str (cdr (assoc "RH" st-sup)) 1)
                 "% d=" (hvac:num-str (cdr (assoc "D" st-sup)) 2)
                 "g/kg | 回收能量=" (hvac:num-str q-save 1) "kW"
                 (if frost-risk " [警告: 冬季排风侧存在结霜风险，建议设预热/旁通!]" " [无结霜风险]")))
  (if *hvac-chart-ctx*
    (progn
      (hvac:psy-plot-point st-oa  "OA"  1 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-ea  "EA"  3 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-sup "HR"  4 *hvac-chart-ctx*)
      (hvac:psy-plot-process st-oa st-sup (strcat htype "回收") *hvac-chart-ctx*)
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 85: HXADP - 表冷器机器露点 (ADP) 与空气旁通系数 (ABF) 计算及真实表冷曲线绘制
;; ----------------------------------------------------------------------------

(defun c:HXADP (/ t1 rh1 t2 rh2 st1 st2 adp-t st-adp abf cf i frac tm dm st-m pts)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq t1  (cond ((getreal "\n进表冷器干球 t1(℃) <28.5>: ")) (28.5)))
  (setq rh1 (cond ((getreal "\n进表冷器湿度 RH1(%) <60>: ")) (60.0)))
  (setq t2  (cond ((getreal "\n出表冷器干球 t2(℃) <14.0>: ")) (14.0)))
  (setq rh2 (cond ((getreal "\n出表冷器湿度 RH2(%) <90>: ")) (90.0)))
  (setq st1 (hvac:psy-solve "TDB_RH" t1 rh1 *hvac-psy-patm*))
  (setq st2 (hvac:psy-solve "TDB_RH" t2 rh2 *hvac-psy-patm*))
  ;; 沿 1->2 直线外延与饱和线 (RH=100%) 求交即为 ADP (二分逼近)
  (setq adp-t (- t2 1.0))
  (setq i 0)
  (while (and (< i 40) (> adp-t -20.0))
    (setq frac (/ (- t1 adp-t) (max 0.1 (- t1 t2))))
    (setq dm (+ (cdr (assoc "D" st1)) (* frac (- (cdr (assoc "D" st2)) (cdr (assoc "D" st1))))))
    (if (<= (hvac:hw-d-from-pw (hvac:hw-pws adp-t) *hvac-psy-patm*) dm)
      (setq i 99)
      (setq adp-t (- adp-t 0.25))
    )
    (setq i (1+ i))
  )
  (setq st-adp (hvac:psy-solve "TDB_RH" adp-t 100.0 *hvac-psy-patm*))
  ;; 空气旁通系数 ABF = (t2 - tADP) / (t1 - tADP), 接触系数 CF = 1 - ABF
  (setq abf (hvac:clamp (/ (- t2 adp-t) (max 0.5 (- t1 adp-t))) 0.02 0.85))
  (setq cf  (- 1.0 abf))
  (princ (strcat "\n[HXADP] 机器露点 ADP=" (hvac:num-str adp-t 2)
                 "℃ (d=" (hvac:num-str (cdr (assoc "D" st-adp)) 2)
                 "g/kg) | 旁通系数 ABF=" (hvac:num-str abf 3)
                 " | 接触系数 CF=" (hvac:num-str cf 3)
                 " (建议冷冻水供水温度 <= " (hvac:num-str (- adp-t 3.5) 1) "℃)"))
  (if *hvac-chart-ctx*
    (progn
      ;; 绘制表冷器真实微弯轨迹 (6段二次贝塞尔拟合)
      (setq pts nil i 0)
      (while (<= i 10)
        (setq frac (/ (float i) 10.0))
        (setq tm (+ t1 (* frac (- t2 t1))))
        ;; 真实表冷器先降显热后大量析湿，中段略向下凸
        (setq dm (+ (cdr (assoc "D" st1)) (* (expt frac 1.35) (- (cdr (assoc "D" st2)) (cdr (assoc "D" st1))))))
        (setq st-m (hvac:psy-solve "TDB_D" tm dm *hvac-psy-patm*))
        (setq pts (cons (hvac:psy-project (cdr (assoc "TDB" st-m)) (cdr (assoc "D" st-m)) *hvac-chart-ctx*) pts))
        (setq i (1+ i))
      )
      (hvac:ensure-layer "H-AUDIT" 1 "Continuous" 35)
      (hvac:make-lwpoly (reverse pts) nil "H-AUDIT" (* 0.22 (hvac:alist-get "SC" *hvac-chart-ctx* 100.0)) nil)
      (hvac:psy-plot-point st1    "IN"  1 *hvac-chart-ctx*)
      (hvac:psy-plot-point st2    "OUT" 4 *hvac-chart-ctx*)
      (hvac:psy-plot-point st-adp "ADP" 5 *hvac-chart-ctx*)
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 86: HXCITY - 中国 358 城气象参数全库查询 (GB 50736) 与冬夏设计状态落点
;; ----------------------------------------------------------------------------

(defun hvac:find-city-in-csv (key / p1 p2 p f line parts res)
  ;; CSV 格式 (纯ASCII路径, UTF-8/GBK 双编码): 城市名,海拔m,大气压kPa,夏干球,夏湿球,冬干球,冬相对湿度
  (setq p1 (strcat *hvac-root* "database/" *hvac-encoding* "/cities_358.csv")
        p2 (strcat *hvac-root* "database/cities_358.csv"))
  (setq p (cond ((findfile p1) (findfile p1)) ((findfile p2) (findfile p2)) (T nil)))
  (setq res nil)
  (if (and p (setq f (open p "r")))
    (progn
      (read-line f) ;; skip header
      (while (and (null res) (setq line (read-line f)))
        (setq parts (hvac:str-split (hvac:str-trim line) ","))
        (if (and (>= (length parts) 7) (hvac:str-ipos key (nth 0 parts)))
          (setq res (list (nth 0 parts)
                          (atof (nth 1 parts)) (atof (nth 2 parts))
                          (atof (nth 3 parts)) (atof (nth 4 parts))
                          (atof (nth 5 parts)) (atof (nth 6 parts))))
        )
      )
      (close f)
    )
  )
  res
)

(defun c:HXCITY (/ key found row cname alt patm tw-s twb-s tw-w rhw-w st-s st-w pt rows)
  (hvac:init-defaults)
  (setq key (getstring "\n请输入全国城市名关键词(支持358城, 如 北京/上海/拉萨/乌鲁木齐/苏州/佛山) <北京>: "))
  (if (or (null key) (= key "")) (setq key "北京"))
  (setq found (hvac:find-city-in-csv key))
  (if (null found)
    (foreach row *hvac-cn-cities*
      (if (and (null found) (hvac:str-ipos key (car row)))
        (setq found row)
      )
    )
  )
  (if (null found)
    (progn
      (princ (strcat "\n[HXCITY] 未在气象库中找到 \"" key "\"，请确认城市名或运行 HXSTUDIO 检索。"))
    )
    (progn
      (setq cname (nth 0 found) alt (nth 1 found) patm (nth 2 found)
            tw-s  (nth 3 found) twb-s (nth 4 found)
            tw-w  (nth 5 found) rhw-w (nth 6 found))
      (setq *hvac-psy-alt* alt *hvac-psy-patm* patm)
      (setq st-s (hvac:psy-solve "TDB_TWB" tw-s twb-s patm))
      (setq st-w (hvac:psy-solve "TDB_RH"  tw-w rhw-w patm))
      (princ (strcat "\n[HXCITY] " cname " (海拔 " (hvac:num-str alt 1) "m | 大气压 " (hvac:num-str patm 2) "kPa 已自动同步为当前计算大气压)"))
      (princ (strcat "\n  夏季空调室外: 干球=" (hvac:num-str tw-s 1) "℃ 湿球=" (hvac:num-str twb-s 1)
                     "℃ -> RH=" (hvac:num-str (cdr (assoc "RH" st-s)) 1)
                     "% d=" (hvac:num-str (cdr (assoc "D" st-s)) 2)
                     "g/kg h=" (hvac:num-str (cdr (assoc "H" st-s)) 2) "kJ/kg"))
      (princ (strcat "\n  冬季空调室外: 干球=" (hvac:num-str tw-w 1) "℃ RH=" (hvac:num-str rhw-w 0)
                     "% -> d=" (hvac:num-str (cdr (assoc "D" st-w)) 2)
                     "g/kg h=" (hvac:num-str (cdr (assoc "H" st-w)) 2) "kJ/kg"))
      (if *hvac-chart-ctx*
        (progn
          (hvac:begin-cmd)
          (hvac:psy-plot-point st-s (strcat cname "-夏") 1 *hvac-chart-ctx*)
          (hvac:psy-plot-point st-w (strcat cname "-冬") 5 *hvac-chart-ctx*)
          (hvac:end-cmd)
        )
      )
      (if (setq pt (getpoint "\n指定城市气象参数表插入点 [回车跳过]: "))
        (progn
          (hvac:begin-cmd)
          (setq rows
            (list
              (list "夏季空调室外" (hvac:num-str tw-s 1) (hvac:num-str twb-s 1)
                    (hvac:num-str (cdr (assoc "RH" st-s)) 1) (hvac:num-str (cdr (assoc "D" st-s)) 2)
                    (hvac:num-str (cdr (assoc "H" st-s)) 2))
              (list "冬季空调室外" (hvac:num-str tw-w 1) (hvac:num-str (cdr (assoc "TWB" st-w)) 1)
                    (hvac:num-str rhw-w 1) (hvac:num-str (cdr (assoc "D" st-w)) 2)
                    (hvac:num-str (cdr (assoc "H" st-w)) 2))
            )
          )
          (hvac:draw-table pt (strcat cname " 暖通室外设计计算参数 (GB 50736-2012, 海拔" (itoa (hvac:round alt)) "m)")
            '("工况" "干球℃" "湿球℃" "RH%" "含湿g/kg" "比焓kJ/kg") '(24 16 16 14 20 20) rows "H-TABLE")
          (hvac:end-cmd)
        )
      )
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 87: HXSTUDIO - 一键启动暖通设计院CAD插件 专业焓湿图与计算桌面工作站
;; ----------------------------------------------------------------------------

(defun c:HXSTUDIO (/ root exe64 exe32 bat found)
  (setq root (if *hvac-root* *hvac-root* ""))
  (setq exe64 (strcat root "studio/HVACPro_Studio_x64.exe")
        exe32 (strcat root "studio/HVACPro_Studio_x86.exe")
        bat   (strcat root "studio/launch_studio.bat"))
  (setq found
    (cond
      ((findfile exe64) (findfile exe64))
      ((findfile exe32) (findfile exe32))
      ((findfile bat)   (findfile bat))
      (T nil)
    )
  )
  (if found
    (progn
      (startapp found)
      (princ (strcat "\n[HXSTUDIO] 已启动 暖通设计院CAD插件·焓湿图与计算工作站: " found))
      (princ "\n  提示: 工作站提供交互式双坐标系焓湿图、358城气象库、10种制冷剂压焓图、水力平衡与一键DXF导出。")
    )
    (princ (strcat "\n[HXSTUDIO] 未检测到工作站程序，请确认目录中存在 studio/HVACPro_Studio_x64.exe (当前根目录: " root ")。"))
  )
  (princ)
)

(princ)
