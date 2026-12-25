;;; ============================================================================
;;; HVACPro - 16_details_blocks.lsp
;;; 国标暖通 DXF 图块库/详图库/多海拔焓湿图浏览器 (350+图块 + 40套详图 + 8张DXF焓湿图)
;;; 及 15 种常用施工大样详图一键参数化生成
;;; 命令(16个): HVBLK, DYFCU, DYFHV, DYPUMP, DYFSQ, DYLQT, DYPYF, DYDN,
;;;             DYSRQ, DYKZ, DYTG, DYXSQ, DYVRV, DYPZX, DYCH, DYAHU
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. DXF 外部图块/详图库索引加载器与原生 INSERT 引擎
;; ----------------------------------------------------------------------------

(defun hvac:lib-index-path (/ p1 p2)
  (setq p1 (strcat *hvac-root* "library/" *hvac-encoding* "/block_index.csv"))
  (setq p2 (strcat *hvac-root* "library/block_index.csv"))
  (cond
    ((findfile p1) (findfile p1))
    ((findfile p2) (findfile p2))
    (T nil)
  )
)

(defun hvac:load-block-index (/ p f line parts cat nm rel desc res)
  ;; CSV 格式: 分类,图块名称,相对路径,说明
  (setq res nil)
  (if (and (setq p (hvac:lib-index-path)) (setq f (open p "r")))
    (progn
      (read-line f) ;; 跳过标题行
      (while (setq line (read-line f))
        (setq parts (hvac:str-split (hvac:str-trim line) ","))
        (if (>= (length parts) 3)
          (progn
            (setq cat  (nth 0 parts)
                  nm   (nth 1 parts)
                  rel  (nth 2 parts)
                  desc (if (>= (length parts) 4) (nth 3 parts) ""))
            (setq res (cons (list cat nm rel desc) res))
          )
        )
      )
      (close f)
    )
  )
  (reverse res)
)

(defun hvac:path-basename-noext (p / norm last-sep nm dot-pos i len c)
  (setq norm (hvac:str-replace "\\" "/" p)
        len (strlen norm)
        last-sep 0
        i 1)
  (while (<= i len)
    (if (= (substr norm i 1) "/") (setq last-sep i))
    (setq i (1+ i))
  )
  (setq nm (substr norm (1+ last-sep))
        len (strlen nm)
        dot-pos 0
        i 1)
  (while (<= i len)
    (if (= (substr nm i 1) ".") (setq dot-pos i))
    (setq i (1+ i))
  )
  (if (> dot-pos 1) (substr nm 1 (1- dot-pos)) nm)
)

(defun hvac:insert-dxf-file (rel-path ins-pt sc rot-deg / full-p win-p blk-nm target prev-ent old-fd old-cmd old-attd old-attr ok)
  ;; 支持相对路径 (library/...) 及绝对路径 (个人/厂家自定义 DXF/DWG)，自动预加载线型并避免重复定义块提示卡死
  (setq full-p
    (cond
      ((and rel-path (findfile rel-path)) (findfile rel-path))
      ((and rel-path *hvac-root* (findfile (strcat *hvac-root* "library/" rel-path)))
       (findfile (strcat *hvac-root* "library/" rel-path)))
      (T nil)
    )
  )
  (if (null full-p)
    (progn
      (princ (strcat "\n[GeekLab 暖通社] 未找到 DXF/DWG 图块文件: " (if rel-path rel-path "")))
      nil
    )
    (progn
      ;; 预加载常用线型，防止目标图块依赖 DASHED/DASHDOT/CENTER 线型
      (hvac:ensure-linetype "DASHED")
      (hvac:ensure-linetype "DASHDOT")
      (hvac:ensure-linetype "CENTER")
      (setq win-p   (hvac:str-replace "/" "\\" full-p)
            blk-nm  (hvac:path-basename-noext full-p)
            target  (if (and blk-nm (> (strlen blk-nm) 0) (tblsearch "BLOCK" blk-nm))
                      blk-nm
                      win-p)
            prev-ent (entlast)
            old-cmd  (getvar "CMDECHO")
            old-fd   (getvar "FILEDIA")
            old-attd (getvar "ATTDIA")
            old-attr (getvar "ATTREQ"))
      (setvar "CMDECHO" 0)
      (if old-fd   (setvar "FILEDIA" 0))
      (if old-attd (setvar "ATTDIA" 0))
      (if old-attr (setvar "ATTREQ" 0))
      (hvac:osnap-off)
      (if (and command-s (= (type command-s) 'SUBR))
        (command-s "_.-INSERT" target ins-pt (float sc) (float sc) (float rot-deg))
        (command   "_.-INSERT" target ins-pt (float sc) (float sc) (float rot-deg))
      )
      ;; 若极少数损坏外部图块导致命令行残留未结束状态，立即安全退回空闲态，杜绝 1.000000 泄漏
      (while (> (getvar "CMDACTIVE") 0)
        (command)
      )
      (hvac:osnap-restore)
      (if old-attr (setvar "ATTREQ" old-attr))
      (if old-attd (setvar "ATTDIA" old-attd))
      (if old-fd   (setvar "FILEDIA" old-fd))
      (if old-cmd  (setvar "CMDECHO" old-cmd))
      (setq ok (and (entlast) (/= (entlast) prev-ent)))
      (if (not ok)
        (princ (strcat "\n[GeekLab 暖通社] 图块插入未生效，请检查文件完整性: " win-p))
      )
      ok
    )
  )
)

;; ----------------------------------------------------------------------------
;; 命令 110: HVBLK - 暖通 712 份原厂与国标零错 R2000 DXF 图块、详图与多海拔焓湿图可视化浏览器
;; ----------------------------------------------------------------------------

(defun hvac:hvblk-update (/ cat-idx cur-cat kw filtered item)
  (setq cat-idx (atoi (get_tile "blk_cat")))
  (setq cur-cat (nth cat-idx *hvac-blk-cats*))
  (setq kw (hvac:str-trim (get_tile "blk_search")))
  (setq filtered nil)
  (foreach item *hvac-blk-all*
    (if (and (or (= cur-cat "全部图库") (= (car item) cur-cat))
             (or (= kw "")
                 (hvac:str-ipos kw (cadr item))
                 (hvac:str-ipos kw (cadddr item))
                 (hvac:str-ipos kw (car item))))
      (setq filtered (cons item filtered))
    )
  )
  (setq *hvac-blk-cur* (reverse filtered))
  (hvac:populate-list "blk_list"
    (mapcar '(lambda (x) (strcat "[" (car x) "] " (cadr x) " - " (cadddr x))) *hvac-blk-cur*))
  (if (> (length *hvac-blk-cur*) 0) (set_tile "blk_list" "0"))
  (set_tile "blk_stat" (strcat "共匹配 " (itoa (length *hvac-blk-cur*)) " / "
                               (itoa (length *hvac-blk-all*)) " 个标准 DXF 图块与详图"))
)

(defun c:HVBLK (/ dcl-id res idx chosen pt sc rot cats item)
  (hvac:init-defaults)
  (setq *hvac-blk-all* (hvac:load-block-index))
  (if (null *hvac-blk-all*)
    (progn
      (princ "\n[HVBLK] 未检测到外部 DXF 图库索引 (library/block_index.csv)，可直接使用 DYFCU~DYAHU 内置详图命令。")
      (princ)
    )
    (progn
      (setq cats '("全部图库"))
      (foreach item *hvac-blk-all*
        (if (not (member (car item) cats))
          (setq cats (append cats (list (car item))))
        )
      )
      (setq *hvac-blk-cats* cats *hvac-blk-cur* nil)
      (setq dcl-id (hvac:open-dialog "hvac_block_browser"))
      (if dcl-id
        (progn
          (hvac:populate-list "blk_cat" *hvac-blk-cats*)
          (set_tile "blk_cat" "0")
          (set_tile "blk_search" "")
          (set_tile "blk_scale" "1.0")
          (set_tile "blk_rot" "0")
          (hvac:hvblk-update)
          (action_tile "blk_cat"    "(hvac:hvblk-update)")
          (action_tile "btn_filter" "(hvac:hvblk-update)")
          (action_tile "blk_list"
            "(if (= $reason 4) (progn (setq idx (atoi $value) sc (atof (get_tile \"blk_scale\")) rot (atof (get_tile \"blk_rot\"))) (done_dialog 1)))")
          (action_tile "btn_ins"
            "(setq idx (atoi (get_tile \"blk_list\")) sc (atof (get_tile \"blk_scale\")) rot (atof (get_tile \"blk_rot\"))) (done_dialog 1)")
          (action_tile "cancel" "(done_dialog 0)")
          (setq res (start_dialog))
          (unload_dialog dcl-id)
          (if (and (= res 1) *hvac-blk-cur* (< idx (length *hvac-blk-cur*)))
            (progn
              (setq chosen (nth idx *hvac-blk-cur*))
              (hvac:begin-cmd)
              (setq pt (getpoint (strcat "\n请指定 [" (cadr chosen) "] 插入点: ")))
              (if pt
                (if (hvac:insert-dxf-file (caddr chosen) pt (if (> sc 0.0) sc 1.0) rot)
                  (princ (strcat "\n[HVBLK] 已插入图块/详图: " (cadr chosen)))
                )
              )
              (hvac:end-cmd)
            )
          )
        )
      )
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 2. 通用详图边框与节点标注辅助函数
;; ----------------------------------------------------------------------------

(defun hvac:detail-frame (org w h title note-lines / sc x0 y0 y-n line)
  (hvac:ensure-layer "H-TABLE" 7 "Continuous" 30)
  (hvac:ensure-layer "H-ANNO"  7 "Continuous" 18)
  (setq sc (/ (float *hvac-scale*) 100.0))
  (setq x0 (car org) y0 (cadr org))
  (hvac:make-rect (list x0 y0) (list (+ x0 (* w sc)) (+ y0 (* h sc))) "H-TABLE" (* 25.0 sc) nil)
  (hvac:make-text (list (+ x0 (* 0.5 w sc)) (- y0 (* 450.0 sc)))
                  title (* 320.0 sc) 0.0 "H-TABLE" "C" nil)
  (setq y-n (- y0 (* 900.0 sc)))
  (foreach line note-lines
    (hvac:make-text (list (+ x0 (* 120.0 sc)) y-n) line (* 200.0 sc) 0.0 "H-ANNO" "L" nil)
    (setq y-n (- y-n (* 320.0 sc)))
  )
  sc
)

;; ----------------------------------------------------------------------------
;; 命令 111~125: 15 套设计院高频暖通施工大样详图一键参数化生成
;; ----------------------------------------------------------------------------

;; 命令 111: DYFCU - 风机盘管标准接管与吊装大样图 (含电动二通阀/Y型过滤器/软接/冷凝水存水弯)
(defun c:DYFCU (/ pt sc x0 y0)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (if (setq pt (getpoint "\n指定风机盘管安装大样图左下角插入点: "))
    (progn
      (setq sc (hvac:detail-frame pt 5200.0 3000.0 "风机盘管(FCU)吊装及水路接管大样图 (1:20)"
                 '("1. 供水管设铜球阀+Y型过滤器+金属软接; 回水管设电动二通阀+平衡阀+铜球阀。"
                   "2. 冷凝水管设水封存水弯(h>=50mm)，坡度>=0.01，采用B1级橡塑保温。")))
      (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35)
      (hvac:ensure-layer "H-PIPE-LDG" 4 "Continuous" 30)
      (hvac:ensure-layer "H-PIPE-LDH" 5 "DASHED" 30)
      (hvac:ensure-layer "H-PIPE-LN"  6 "DASHDOT" 25)
      (setq x0 (car pt) y0 (cadr pt))
      ;; 吊杆与楼板线
      (hvac:make-line (list (+ x0 (* 400.0 sc)) (+ y0 (* 2600.0 sc))) (list (+ x0 (* 4800.0 sc)) (+ y0 (* 2600.0 sc))) "H-TABLE" nil)
      (hvac:make-line (list (+ x0 (* 1400.0 sc)) (+ y0 (* 2600.0 sc))) (list (+ x0 (* 1400.0 sc)) (+ y0 (* 1900.0 sc))) "H-ANNO" nil)
      (hvac:make-line (list (+ x0 (* 2800.0 sc)) (+ y0 (* 2600.0 sc))) (list (+ x0 (* 2800.0 sc)) (+ y0 (* 1900.0 sc))) "H-ANNO" nil)
      ;; FCU 机身 + 回风箱 + 送风帆布软接
      (hvac:make-rect (list (+ x0 (* 1200.0 sc)) (+ y0 (* 1300.0 sc))) (list (+ x0 (* 3000.0 sc)) (+ y0 (* 1900.0 sc))) "H-EQUIP" (* 25.0 sc) nil)
      (hvac:make-text (list (+ x0 (* 2100.0 sc)) (+ y0 (* 1600.0 sc))) "FCU 暗装风机盘管" (* 180.0 sc) 0.0 "H-EQUIP" "MC" nil)
      ;; 供水(蓝) + 回水(青虚) + 冷凝水存水弯
      (hvac:make-line (list (+ x0 (* 3000.0 sc)) (+ y0 (* 1750.0 sc))) (list (+ x0 (* 4600.0 sc)) (+ y0 (* 1750.0 sc))) "H-PIPE-LDG" nil)
      (hvac:make-text (list (+ x0 (* 3800.0 sc)) (+ y0 (* 1900.0 sc))) "供水: 球阀+Y滤+软接" (* 140.0 sc) 0.0 "H-ANNO" "C" nil)
      (hvac:make-line (list (+ x0 (* 3000.0 sc)) (+ y0 (* 1450.0 sc))) (list (+ x0 (* 4600.0 sc)) (+ y0 (* 1450.0 sc))) "H-PIPE-LDH" nil)
      (hvac:make-text (list (+ x0 (* 3800.0 sc)) (+ y0 (* 1260.0 sc))) "回水: 软接+电动二通阀+球阀" (* 140.0 sc) 0.0 "H-ANNO" "C" nil)
      (hvac:make-lwpoly
        (list (list (+ x0 (* 3000.0 sc)) (+ y0 (* 1300.0 sc)))
              (list (+ x0 (* 3400.0 sc)) (+ y0 (* 1300.0 sc)))
              (list (+ x0 (* 3400.0 sc)) (+ y0 (* 920.0 sc)))
              (list (+ x0 (* 3700.0 sc)) (+ y0 (* 920.0 sc)))
              (list (+ x0 (* 3700.0 sc)) (+ y0 (* 1100.0 sc)))
              (list (+ x0 (* 4600.0 sc)) (+ y0 (* 1020.0 sc))))
        nil "H-PIPE-LN" (* 20.0 sc) nil)
      (hvac:make-text (list (+ x0 (* 3600.0 sc)) (+ y0 (* 720.0 sc))) "冷凝水存水弯(i>=0.01)" (* 140.0 sc) 0.0 "H-ANNO" "C" nil)
      (princ "\n[DYFCU] 风机盘管安装及接管大样图已生成。")
    )
  )
  (hvac:end-cmd)
)

;; 命令 112: DYFHV - 防火阀穿防火墙独立支吊架安装大样 (GB 51251 / GB 50016)
(defun c:DYFHV (/ pt sc x0 y0)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (if (setq pt (getpoint "\n指定防火阀穿防火墙大样图左下角插入点: "))
    (progn
      (setq sc (hvac:detail-frame pt 4800.0 2800.0 "防火阀(70℃/280℃)穿防火墙安装大样图"
                 '("1. 防火阀距防火墙表面距离 <= 200mm，穿墙段钢板厚 >= 1.6mm，缝隙用防火封堵材料填实。"
                   "2. 防火阀必须设置独立支吊架，防止火灾时风管变形导致阀门失效。")))
      (hvac:ensure-layer "H-DUCT-PY" 1 "Continuous" 35)
      (hvac:ensure-layer "H-VALVE" 1 "Continuous" 30)
      (setq x0 (car pt) y0 (cadr pt))
      ;; 防火墙剖面
      (hvac:make-rect (list (+ x0 (* 2100.0 sc)) (+ y0 (* 400.0 sc))) (list (+ x0 (* 2450.0 sc)) (+ y0 (* 2500.0 sc))) "H-TABLE" (* 30.0 sc) nil)
      (hvac:make-text (list (+ x0 (* 2275.0 sc)) (+ y0 (* 2250.0 sc))) "防火墙" (* 160.0 sc) 0.0 "H-ANNO" "MC" nil)
      ;; 穿墙风管与<=200mm处防火阀
      (hvac:make-rect (list (+ x0 (* 500.0 sc)) (+ y0 (* 1150.0 sc))) (list (+ x0 (* 4300.0 sc)) (+ y0 (* 1750.0 sc))) "H-DUCT-PY" (* 20.0 sc) nil)
      (hvac:make-rect (list (+ x0 (* 2550.0 sc)) (+ y0 (* 1100.0 sc))) (list (+ x0 (* 3050.0 sc)) (+ y0 (* 1800.0 sc))) "H-VALVE" (* 30.0 sc) nil)
      (hvac:make-line (list (+ x0 (* 2550.0 sc)) (+ y0 (* 1100.0 sc))) (list (+ x0 (* 3050.0 sc)) (+ y0 (* 1800.0 sc))) "H-VALVE" nil)
      ;; 独立吊杆
      (hvac:make-line (list (+ x0 (* 2800.0 sc)) (+ y0 (* 1800.0 sc))) (list (+ x0 (* 2800.0 sc)) (+ y0 (* 2550.0 sc))) "H-AUDIT" nil)
      (hvac:make-text (list (+ x0 (* 3400.0 sc)) (+ y0 (* 2150.0 sc))) "独立支吊架(强制)" (* 150.0 sc) 0.0 "H-ANNO" "L" nil)
      (hvac:make-text (list (+ x0 (* 2800.0 sc)) (+ y0 (* 850.0 sc))) "距墙<=200mm | 钢板>=1.6mm" (* 150.0 sc) 0.0 "H-ANNO" "C" nil)
      (princ "\n[DYFHV] 防火阀穿墙独立支架大样图已生成。")
    )
  )
  (hvac:end-cmd)
)

;; 命令 113: DYPUMP - 循环水泵减振基础与进出口标准配管大样
(defun c:DYPUMP (/ pt sc x0 y0)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (if (setq pt (getpoint "\n指定水泵安装及配管大样图插入点: "))
    (progn
      (setq sc (hvac:detail-frame pt 5200.0 3000.0 "空调循环水泵减振基础与配管大样图"
                 '("1. 入口: 蝶阀->Y型过滤器->橡胶软接->偏心异径管(顶平防气囊)->水泵吸入口。"
                   "2. 出口: 水泵->同心异径管->软接->压力表->缓闭止回阀->蝶阀; 配惰性混凝土减振基座。")))
      (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35)
      (hvac:ensure-layer "H-PIPE-LDG" 4 "Continuous" 30)
      (setq x0 (car pt) y0 (cadr pt))
      ;; 混凝土基座 + 弹簧减振器
      (hvac:make-rect (list (+ x0 (* 1500.0 sc)) (+ y0 (* 450.0 sc))) (list (+ x0 (* 3700.0 sc)) (+ y0 (* 800.0 sc))) "H-TABLE" (* 25.0 sc) nil)
      (hvac:make-text (list (+ x0 (* 2600.0 sc)) (+ y0 (* 625.0 sc))) "C25混凝土惰性基座 + 弹簧减振器" (* 140.0 sc) 0.0 "H-ANNO" "MC" nil)
      ;; 水泵 + 电机
      (hvac:make-circle (list (+ x0 (* 2100.0 sc)) (+ y0 (* 1350.0 sc))) (* 420.0 sc) "H-EQUIP" nil)
      (hvac:make-rect (list (+ x0 (* 2600.0 sc)) (+ y0 (* 980.0 sc))) (list (+ x0 (* 3500.0 sc)) (+ y0 (* 1680.0 sc))) "H-EQUIP" (* 25.0 sc) nil)
      (hvac:make-text (list (+ x0 (* 3050.0 sc)) (+ y0 (* 1330.0 sc))) "电机" (* 160.0 sc) 0.0 "H-EQUIP" "MC" nil)
      ;; 吸入管与吐出管
      (hvac:make-line (list (+ x0 (* 400.0 sc)) (+ y0 (* 1350.0 sc))) (list (+ x0 (* 1680.0 sc)) (+ y0 (* 1350.0 sc))) "H-PIPE-LDG" nil)
      (hvac:make-text (list (+ x0 (* 1000.0 sc)) (+ y0 (* 1550.0 sc))) "蝶阀+Y滤+软接+顶平偏心" (* 130.0 sc) 0.0 "H-ANNO" "C" nil)
      (hvac:make-line (list (+ x0 (* 2100.0 sc)) (+ y0 (* 1770.0 sc))) (list (+ x0 (* 2100.0 sc)) (+ y0 (* 2600.0 sc))) "H-PIPE-LDG" nil)
      (hvac:make-text (list (+ x0 (* 2250.0 sc)) (+ y0 (* 2300.0 sc))) "软接+压力表+止回阀+蝶阀" (* 135.0 sc) 0.0 "H-ANNO" "L" nil)
      (princ "\n[DYPUMP] 水泵减振与配管大样图已生成。")
    )
  )
  (hvac:end-cmd)
)

;; 通用模块化标准施工详图构造器 (边到边洁净管路连接，不穿字、清晰规范)
(defun hvac:draw-std-detail (title sub-boxes pipe-note1 pipe-note2 / pt sc x0 y0 box prev-x prev-y cur-x cur-y)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (if (setq pt (getpoint (strcat "\n指定 [" title "] 插入点: ")))
    (progn
      (setq sc (hvac:detail-frame pt 5000.0 2900.0 title (list pipe-note1 pipe-note2)))
      (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 30)
      (hvac:ensure-layer "H-PIPE-LDG" 4 "Continuous" 25)
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (setq x0 (car pt) y0 (cadr pt) prev-x nil prev-y nil)
      (foreach box sub-boxes
        (hvac:make-rect (list (+ x0 (* (nth 0 box) sc)) (+ y0 (* (nth 1 box) sc)))
                        (list (+ x0 (* (nth 2 box) sc)) (+ y0 (* (nth 3 box) sc)))
                        "H-EQUIP" (* 22.0 sc) nil)
        (hvac:make-text (list (+ x0 (* (* 0.5 (+ (nth 0 box) (nth 2 box))) sc))
                              (+ y0 (* (* 0.5 (+ (nth 1 box) (nth 3 box))) sc)))
                        (nth 4 box) (* 145.0 sc) 0.0 "H-ANNO" "MC" nil)
        ;; 仅在水平相邻模块的外壁端口间画连接管，绝不穿过方框文字
        (setq cur-x (+ x0 (* (nth 0 box) sc))
              cur-y (+ y0 (* (* 0.5 (+ (nth 1 box) (nth 3 box))) sc)))
        (if (and prev-x (> (- cur-x prev-x) (* 60.0 sc)) (< (abs (- cur-y prev-y)) (* 450.0 sc)))
          (hvac:make-line (list prev-x (* 0.5 (+ prev-y cur-y)))
                          (list cur-x  (* 0.5 (+ prev-y cur-y))) "H-PIPE-LDG" nil)
        )
        (setq prev-x (+ x0 (* (nth 2 box) sc)) prev-y cur-y)
      )
      (princ (strcat "\n[暖通设计院CAD插件] 已生成施工大样详图: " title))
    )
  )
  (hvac:end-cmd)
)

;; 命令 114: DYFSQ - 分集水器及旁通压差控制大样
(defun c:DYFSQ ()
  (hvac:draw-std-detail "分集水器与自动压差旁通阀安装大样"
    '((700 1800 3800 2250 "分水器 DN400 (温度计/压力表/自动排气阀)")
      (700 700  3800 1150 "集水器 DN400 (排污阀DN50/温压测点)")
      (3950 1150 4550 1800 "压差旁通阀"))
    "1. 分集水器筒体材质Q235-B，工作压力1.0~1.6MPa，底部设型钢支座。"
    "2. 分集水器间设电动压差旁通阀，保障冷水机组最小流量保护。")
)

;; 命令 115: DYLQT - 冷却塔屋面安装及连通平衡管大样
(defun c:DYLQT ()
  (hvac:draw-std-detail "冷却塔屋面减振基础与集水盘连通管大样"
    '((800 950 2200 2350 "冷却塔 1#")
      (2800 950 4200 2350 "冷却塔 2#")
      (1900 450 3100 850 "均压连通平衡管 >=DN150"))
    "1. 多台冷却塔并联时须设不小于最大出水管径的集水盘连通平衡管，防止溢流抽空。"
    "2. 进出水支管设电动蝶阀与冷机连锁启停，底部配阻尼弹簧减振器与混凝土条基。")
)

;; 命令 116: DYPYF - 屋面/机房排烟风机防雨百叶与柔性短管安装大样
(defun c:DYPYF ()
  (hvac:draw-std-detail "消防排烟风机(280℃)减振与不燃软接大样"
    '((600 1050 1350 1850 "280℃防火阀")
      (1600 1000 3200 1900 "高温消防排烟风机 (280℃运行30min)")
      (3500 1050 4400 1850 "消声器+防雨百叶"))
    "1. 排烟风机入口总管设280℃排烟防火阀，并连锁停风机 (GB 51251强条)。"
    "2. 进出口采用不燃硅钛布防火柔性短管(150~250mm)，吊装采用弹簧减振吊架。")
)

;; 命令 117: DYDN - 低温热水地板辐射采暖地面构造剖面大样
(defun c:DYDN ()
  (hvac:draw-std-detail "低温热水地板辐射采暖(地暖)地面构造大样"
    '((600 450 4400 800  "结构楼板 + 找平层")
      (600 800 4400 1200 "20mm挤塑聚苯板XPS保温 + 真空镀铝反射膜")
      (600 1200 4400 1750 "PE-RT dn20盘管(间距150-200) + 钢丝网 + 50mm豆石混凝土")
      (600 1750 4400 2150 "地砖/木地板面层 (靠墙设20mm伸缩缝保温条)"))
    "1. 地暖单环路管长 <= 120m，各环路长度差 <= 15%，严禁地面下有接头。"
    "2. 填充层养护前保持盘管内水压 >= 0.4MPa，过门及大面积房间每6m设伸缩缝。")
)

;; 命令 118: DYSRQ - 散热器明装/暗装及恒温控制阀大样
(defun c:DYSRQ ()
  (hvac:draw-std-detail "散热器安装与恒温控制阀(TRV)接管大样"
    '((1400 850 3600 2100 "散热器 (距墙35mm, 距地150mm, 窗台下居中)")
      (600 1750 1250 2050 "高阻恒温阀")
      (3750 850 4400 1150 "锁闭回水阀"))
    "1. 上进下出异侧接管效率最高，进水设两通恒温控制阀(TRV)，顶部设手动跑风。"
    "2. 跨越管双管系统按 GB 50736 设分室控温，立管设热膨胀伸缩器。")
)

;; 命令 119: DYKZ - 机电抗震支吊架单/双管侧向与纵向斜撑大样
(defun c:DYKZ ()
  (hvac:draw-std-detail "机电抗震支吊架(侧向/纵向 45度斜撑)大样 (GB 50981)"
    '((800 2200 4200 2500 "钢筋混凝土楼板 (后扩底锚栓 >=M12)")
      (1600 800 3400 1650 "风管/水管 + C41x41x2.5热镀锌槽钢横担")
      (700 1200 1450 2150 "45度侧向抗震斜撑")
      (3550 1200 4300 2150 "45度纵向抗震斜撑"))
    "1. 斜撑与吊杆夹角宜为45度(允许30~60度)，槽钢与连接件须通过国家抗震循环荷载检测。"
    "2. 风管 >=0.38m2 / D>=700、水管 >=DN65、防排烟全部风管须强制设置。")
)

;; 命令 120: DYTG - 刚性/柔性防水套管穿地下室外墙与防火墙大样
(defun c:DYTG ()
  (hvac:draw-std-detail "穿墙刚性/柔性防水套管预埋安装大样 (02S404)"
    '((1900 450 3100 2450 "地下室外墙/水池壁 (加止水翼环)")
      (800 1150 4200 1750 "工作管道 + 套管(比管道大2号, 翼环满焊)")
      (3250 1100 3850 1800 "压兰密封圈"))
    "1. 管道穿地下室外墙及水池壁设柔性/刚性防水套管，翼环双面满焊防渗漏。"
    "2. 穿楼板套管高出装饰地面20mm(卫生间/机房50mm)，穿防火墙采用不燃阻火封堵。")
)

;; 命令 121: DYXSQ - 阻抗复合消声器与弯头消声导流片大样
(defun c:DYXSQ ()
  (hvac:draw-std-detail "阻抗复合片式消声器及消声弯头安装大样"
    '((800 1000 4200 1900 "阻抗复合消声器 (片厚100/片距100/吸声离心玻璃棉48kg/m3)")
      (1100 2000 3900 2350 "独立承重吊架 (禁止由风管法兰悬空承重)"))
    "1. 消声器内通道风速宜控制在 5~8 m/s，避免产生二次气流再生噪声。"
    "2. 消声器须设独立支吊架，防潮场合吸声棉外包玻璃丝布+微穿孔镀锌板。")
)

;; 命令 122: DYVRV - 多联机(VRV)分歧管水平安装与存油弯大样
(defun c:DYVRV ()
  (hvac:draw-std-detail "多联机(VRV/VRF)铜管分歧管及立管存油弯大样"
    '((600 1150 1800 1750 "主管直管段 >=500mm")
      (1900 1100 3100 1800 "Y型分歧管 (水平+-15度或垂直)")
      (3300 1150 4400 1750 "立管每8~10m设存油弯"))
    "1. 分歧管前后必须保留 >=500mm 直管段，严禁紧贴弯头安装造成偏流噪声。"
    "2. 充氮保护焊接(0.02MPa氮气)，R410A 气密试压 4.0MPa 保压 24h，抽真空至 -0.1MPa。")
)

;; 命令 123: DYPZX - 闭式定压补水膨胀罐与安全阀配管大样
(defun c:DYPZX ()
  (hvac:draw-std-detail "闭式隔膜膨胀罐定压补水装置配管大样"
    '((800 700 2000 2250 "隔膜气压膨胀罐 (预充氮气压力=静压+0.03MPa)")
      (2350 900 3450 1750 "双台定压补水泵(一用一备)")
      (3650 850 4450 1950 "软化水箱+浮球阀"))
    "1. 膨胀管接入空调循环水泵吸入侧总管，管路上严禁装设易误关的普通截断阀(宜用铅封阀)。"
    "2. 设安全泄压阀、电接点压力表与自动排气装置，泄压管引至机房排水地漏。")
)

;; 命令 124: DYCH - 冷水机组机房接管、水流开关与检修空间大样
(defun c:DYCH ()
  (hvac:draw-std-detail "水冷螺杆/离心式冷水机组安装与配管大样"
    '((700 700 2700 2150 "冷水机组主机 (蒸发器+冷凝器)")
      (2850 700 4400 2150 "抽管检修预留净距 >= 筒体长度L"))
    "1. 蒸发器/冷凝器进出口设温度计、压力表、橡胶软接、靶式水流开关与电动蝶阀。"
    "2. 机组四周留 >=1.2m 通道，一端预留不小于蒸发器长度的清洗抽管检修空间。")
)

;; 命令 125: DYAHU - 组合式空气处理机组(AHU)水封与功能段大样
(defun c:DYAHU ()
  (hvac:draw-std-detail "组合式空调机组(AHU)功能段与负压水封大样"
    '((450 1100 1150 2050 "新回混风段")
      (1150 1100 1850 2050 "初+中效过滤")
      (1850 1100 2750 2050 "表冷+加湿段")
      (2750 1100 3650 2050 "变频风机段")
      (3650 1100 4550 2050 "出风消声段"))
    "1. 负压段凝结水排放必须设深水封: H1 >= 机组内负压(mmH2O) + 50mm，严禁直排漏风。"
    "2. 表冷器水管遵循下进上出逆流接管，配比例积分电动两通调节阀、静态平衡阀及防冻开关。")
)

(princ)
