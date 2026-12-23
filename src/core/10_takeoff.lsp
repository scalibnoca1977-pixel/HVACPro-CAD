;;; ============================================================================
;;; HVACPro - 10_takeoff.lsp
;;; 暖通工程量统计、国标材料表生成、CSV导出与施工图设计说明生成模块 (5个核心命令)
;;; 命令: CLFG(风管统计), CLSG(水管统计), CLSB(设备阀门统计), CLTJ(通用线长面积), SJSM(设计说明)
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 命令 50: CLFG - 风管长度、镀锌钢板展开面积与厚度统计 (GB 50243-2016 + CAD表 + CSV)
;; ----------------------------------------------------------------------------

(defun c:CLFG (/ ss i ent xd sys shape w h ins len-m perim area-m2 ins-a
                 key acc cur-val rows tot-len tot-area tot-ins pt csv-p
                 parts pcls thk)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选要统计的风管范围 (回车统计全图所有 HVACPro 风管): ")
  (setq ss (ssget '((0 . "LWPOLYLINE"))))
  (if (null ss) (setq ss (ssget "X" '((0 . "LWPOLYLINE")))))
  (if ss
    (progn
      (setq acc nil i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) xd (hvac:xdata-get ent))
        (if (and xd (= (hvac:alist-get "TYPE" xd "") "DUCT"))
          (progn
            (setq sys   (hvac:alist-get "SYS" xd "SF")
                  shape (hvac:alist-get "SHAPE" xd "RECT")
                  w     (atof (hvac:alist-get "W" xd "500"))
                  h     (atof (hvac:alist-get "H" xd "400"))
                  ins   (atof (hvac:alist-get "INS" xd "0")))
            (setq len-m (/ (hvac:ent-length ent) 1000.0))
            (setq perim (if (= shape "ROUND")
                          (* *hvac-pi* (/ w 1000.0))
                          (* 2.0 (+ (/ w 1000.0) (/ h 1000.0)))))
            (setq area-m2 (* perim len-m))
            (setq ins-a (if (> ins 0.0)
                          (* (+ perim (* 8.0 (/ ins 1000.0))) len-m)
                          0.0))
            (setq key (strcat sys "|" shape "|" (itoa (fix w)) "|" (itoa (fix h)) "|" (itoa (fix ins))))
            (setq cur-val (hvac:alist-get key acc '(0.0 0.0 0.0)))
            (setq acc (hvac:alist-set key
                        (list (+ (nth 0 cur-val) len-m)
                              (+ (nth 1 cur-val) area-m2)
                              (+ (nth 2 cur-val) ins-a))
                        acc))
          )
        )
        (setq i (1+ i))
      )
      (if (null acc)
        (princ "\n[CLFG] 未检测到含 HVACPro 属性的风管对象。提示: 请使用 FD/FDS 绘制风管或用 CLTJ 统计普通线条。")
        (progn
          (setq rows nil tot-len 0.0 tot-area 0.0 tot-ins 0.0)
          (foreach pair acc
            (setq parts (hvac:str-split (car pair) "|"))
            (setq sys (nth 0 parts) shape (nth 1 parts)
                  w (atof (nth 2 parts)) h (atof (nth 3 parts)) ins (atof (nth 4 parts)))
            (setq pcls (if (or (= sys "PY") (= sys "JY")) "HIGH" "LOW"))
            (setq thk (hvac:std-duct-thickness (if (= shape "ROUND") w (max w h)) pcls))
            (setq len-m (nth 0 (cdr pair)) area-m2 (nth 1 (cdr pair)) ins-a (nth 2 (cdr pair)))
            (setq tot-len (+ tot-len len-m) tot-area (+ tot-area area-m2) tot-ins (+ tot-ins ins-a))
            (setq rows
              (append rows
                (list
                  (list sys
                        (if (= shape "ROUND") (strcat "D" (itoa (fix w))) (strcat (itoa (fix w)) "x" (itoa (fix h))))
                        (strcat (hvac:num-str thk 2) "mm")
                        (hvac:num-str len-m 2)
                        (hvac:num-str area-m2 2)
                        (if (> ins 0.0) (strcat (itoa (fix ins)) "mm / " (hvac:num-str ins-a 2) "m2") "无"))
                )
              )
            )
          )
          (setq rows (append rows
                       (list (list "合计" "-" "-" (hvac:num-str tot-len 2)
                                   (hvac:num-str tot-area 2) (strcat (hvac:num-str tot-ins 2) "m2")))))
          (princ (strcat "\n[CLFG] 风管统计完成: 总长 " (hvac:num-str tot-len 2)
                         " m | 镀锌钢板总面积 " (hvac:num-str tot-area 2) " m2"))
          (if (setq pt (getpoint "\n点选插入风管材料统计表位置 [回车跳过]: "))
            (hvac:draw-table pt "通风与空调风管工程量统计表 (GB 50243-2016)"
              '("系统" "风管规格(mm)" "板厚" "长度(m)" "展开面积(m2)" "保温规格/面积")
              '(16 28 16 18 24 32) rows "H-TABLE")
          )
          (initget "Yes No")
          (if (= (getkword "\n是否导出 Excel 兼容 CSV 表格? [Yes/No] <No>: ") "Yes")
            (if (setq csv-p (getfiled "导出风管工程量表" "风管工程量统计表.csv" "csv" 1))
              (progn
                (hvac:write-csv csv-p '("系统" "风管规格(mm)" "钢板厚度" "长度(m)" "展开面积(m2)" "保温") rows)
                (princ (strcat "\n[CLFG] 已导出 CSV: " csv-p))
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
;; 命令 51: CLSG - 水管按系统与管径分类长度统计 (CAD表 + CSV)
;; ----------------------------------------------------------------------------

(defun c:CLSG (/ ss i ent xd sys dn len-m key acc cur-val rows tot-len parts spec ins pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选要统计的水管范围 (回车统计全图所有 HVACPro 水管): ")
  (setq ss (ssget '((0 . "LWPOLYLINE,LINE"))))
  (if (null ss) (setq ss (ssget "X" '((0 . "LWPOLYLINE,LINE")))))
  (if ss
    (progn
      (setq acc nil i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) xd (hvac:xdata-get ent))
        (if (and xd (= (hvac:alist-get "TYPE" xd "") "PIPE"))
          (progn
            (setq sys (hvac:alist-get "SYS" xd "LDG")
                  dn  (hvac:alist-get "DN" xd "50"))
            (setq len-m (/ (hvac:ent-length ent) 1000.0))
            (setq key (strcat sys "|" dn))
            (setq cur-val (hvac:alist-get key acc 0.0))
            (setq acc (hvac:alist-set key (+ cur-val len-m) acc))
          )
        )
        (setq i (1+ i))
      )
      (if (null acc)
        (princ "\n[CLSG] 未检测到含 HVACPro 属性的水管对象。")
        (progn
          (setq rows nil tot-len 0.0)
          (foreach pair acc
            (setq parts (hvac:str-split (car pair) "|"))
            (setq sys (nth 0 parts) dn (nth 1 parts) len-m (cdr pair))
            (setq tot-len (+ tot-len len-m))
            (setq ins (if (hvac:str-is-num-p dn)
                        (strcat (itoa (nth 4 (hvac:pipe-spec (atoi dn)))) "mm")
                        "20mm"))
            (setq rows (append rows
                         (list (list sys (if (hvac:str-is-num-p dn) (strcat "DN" dn) dn)
                                     (hvac:num-str len-m 2)
                                     (if (member sys '("LQG" "LQH")) "不保温" ins)))))
          )
          (setq rows (append rows (list (list "合计" "-" (hvac:num-str tot-len 2) "-"))))
          (princ (strcat "\n[CLSG] 水管统计完成: 总长度 " (hvac:num-str tot-len 2) " m"))
          (if (setq pt (getpoint "\n点选插入水管材料统计表位置 [回车跳过]: "))
            (hvac:draw-table pt "空调及采暖管道工程量统计表"
              '("系统代号" "公称管径" "总长度(m)" "建议保温")
              '(22 24 24 24) rows "H-TABLE")
          )
          (initget "Yes No")
          (if (= (getkword "\n是否导出 Excel 兼容 CSV 表格? [Yes/No] <No>: ") "Yes")
            (if (setq csv-p (getfiled "导出水管工程量表" "水管工程量统计表.csv" "csv" 1))
              (progn
                (hvac:write-csv csv-p '("系统代号" "公称管径" "总长度(m)" "建议保温") rows)
                (princ (strcat "\n[CLSG] 已导出 CSV: " csv-p))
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
;; 命令 52: CLSB - 主要设备、风口与阀门数量汇总材料表 (CAD表 + CSV)
;; ----------------------------------------------------------------------------

(defun c:CLSB (/ ss i ent xd etype cat name spec key acc cur-cnt rows idx parts pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选统计范围 (回车统计全图设备/风口/阀门): ")
  (setq ss (ssget))
  (if (null ss) (setq ss (ssget "X")))
  (if ss
    (progn
      (setq acc nil i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) xd (hvac:xdata-get ent))
        (if xd
          (progn
            (setq etype (hvac:alist-get "TYPE" xd ""))
            (cond
              ((= etype "EQUIP")
               (setq cat "暖通设备"
                     name (hvac:alist-get "NAME" xd "设备")
                     spec (hvac:alist-get "SPEC" xd "-"))
              )
              ((= etype "DIFF")
               (setq cat "末端风口"
                     name (hvac:alist-get "SUB" xd "风口")
                     spec (strcat (hvac:alist-get "W" xd "") "x" (hvac:alist-get "H" xd "")
                                  " Q=" (hvac:alist-get "Q" xd "0")))
              )
              ((= etype "DVALVE")
               (setq cat "风管阀件"
                     name (hvac:alist-get "NAME" xd (hvac:alist-get "SUB" xd "风阀"))
                     spec (strcat "W=" (hvac:alist-get "W" xd "-")))
              )
              ((= etype "WVALVE")
               (setq cat "水管阀件"
                     name (hvac:alist-get "NAME" xd (hvac:alist-get "SUB" xd "水阀"))
                     spec (strcat "DN" (hvac:alist-get "DN" xd "-")))
              )
              (T (setq cat nil))
            )
            (if cat
              (progn
                (setq key (strcat cat "|" name "|" spec))
                (setq cur-cnt (hvac:alist-get key acc 0))
                (setq acc (hvac:alist-set key (1+ cur-cnt) acc))
              )
            )
          )
        )
        (setq i (1+ i))
      )
      (if (null acc)
        (princ "\n[CLSB] 未检测到设备/风口/阀门统计对象。")
        (progn
          (setq rows nil idx 1)
          (foreach pair acc
            (setq parts (hvac:str-split (car pair) "|"))
            (setq rows (append rows
                         (list (list (itoa idx) (nth 0 parts) (nth 1 parts) (nth 2 parts)
                                     (itoa (cdr pair)) "台/个"))))
            (setq idx (1+ idx))
          )
          (princ (strcat "\n[CLSB] 设备材料统计完成，共 " (itoa (length rows)) " 个规格项。"))
          (if (setq pt (getpoint "\n点选插入主要设备及材料表位置 [回车跳过]: "))
            (hvac:draw-table pt "暖通空调主要设备及阀件材料表"
              '("序号" "类别" "名称/型号" "主要规格参数" "数量" "单位")
              '(12 22 30 42 14 14) rows "H-TABLE")
          )
          (initget "Yes No")
          (if (= (getkword "\n是否导出 Excel 兼容 CSV 表格? [Yes/No] <No>: ") "Yes")
            (if (setq csv-p (getfiled "导出设备材料表" "主要设备材料表.csv" "csv" 1))
              (progn
                (hvac:write-csv csv-p '("序号" "类别" "名称/型号" "主要规格参数" "数量" "单位") rows)
                (princ (strcat "\n[CLSB] 已导出 CSV: " csv-p))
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
;; 命令 53: CLTJ - 通用图元总长度与闭合面积按图层统计 (类似 TLEN / Obmiar)
;; ----------------------------------------------------------------------------

(defun c:CLTJ (/ ss i ent ed lay len-m area-m2 acc cur tot-l tot-a rows pt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请选择要统计总长度与面积的图元 (LINE / LWPOLYLINE / ARC / CIRCLE): ")
  (setq ss (ssget '((0 . "LINE,LWPOLYLINE,ARC,CIRCLE"))))
  (if ss
    (progn
      (setq acc nil i 0 tot-l 0.0 tot-a 0.0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent) lay (cdr (assoc 8 ed)))
        (setq len-m (/ (hvac:ent-length ent) 1000.0))
        (setq area-m2 (/ (hvac:ent-area ent) 1000000.0))
        (setq cur (hvac:alist-get lay acc '(0 0.0 0.0)))
        (setq acc (hvac:alist-set lay (list (1+ (nth 0 cur)) (+ (nth 1 cur) len-m) (+ (nth 2 cur) area-m2)) acc))
        (setq tot-l (+ tot-l len-m) tot-a (+ tot-a area-m2))
        (setq i (1+ i))
      )
      (princ "\n--- 按图层统计结果 ---")
      (setq rows nil)
      (foreach pair acc
        (princ (strcat "\n  图层: " (car pair) " | 数量: " (itoa (nth 0 (cdr pair)))
                       " | 总长: " (hvac:num-str (nth 1 (cdr pair)) 2) " m"
                       " | 面积: " (hvac:num-str (nth 2 (cdr pair)) 2) " m2"))
        (setq rows (append rows
                     (list (list (car pair) (itoa (nth 0 (cdr pair)))
                                 (hvac:num-str (nth 1 (cdr pair)) 2)
                                 (hvac:num-str (nth 2 (cdr pair)) 2)))))
      )
      (setq rows (append rows (list (list "合计" (itoa (sslength ss))
                                          (hvac:num-str tot-l 2) (hvac:num-str tot-a 2)))))
      (princ (strcat "\n[CLTJ] 合计: " (itoa (sslength ss)) " 个对象 | 总长 = "
                     (hvac:num-str tot-l 2) " m | 总面积 = " (hvac:num-str tot-a 2) " m2"))
      (if (setq pt (getpoint "\n点选插入统计表位置 [回车跳过]: "))
        (hvac:draw-table pt "图元长度与面积分类统计表"
          '("图层名称" "图元数量" "总长度(m)" "总面积(m2)")
          '(36 18 24 24) rows "H-TABLE")
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 54: SJSM - 暖通空调施工图设计与施工说明一键生成
;; ----------------------------------------------------------------------------

(defun c:SJSM (/ pt txt lay sc)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq pt (getpoint "\n指定暖通设计及施工说明左上角插入点: "))
  (if pt
    (progn
      (setq sc (float *hvac-scale*))
      (setq lay (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18))
      (setq txt
        (strcat
          "暖通空调设计与施工总说明\\P"
          "一、设计依据\\P"
          "1. 《民用建筑供暖通风与空气调节设计规范》 GB 50736-2012\\P"
          "2. 《建筑设计防火规范》 GB 50016-2014 (2018年版)\\P"
          "3. 《建筑防烟排烟系统技术标准》 GB 51251-2017\\P"
          "4. 《建筑节能与可再生能源利用通用规范》 GB 55015-2021\\P"
          "5. 《通风与空调工程施工质量验收规范》 GB 50243-2016\\P"
          "\\P"
          "二、风管系统制作与安装\\P"
          "1. 空调、通风风管采用优质镀锌钢板制作，板厚按 GB 50243-2016 表4.2.3-1 执行。\\P"
          "2. 排烟及加压送风风管钢板厚度按高压系统选用，耐火极限满足 GB 51251-2017 要求。\\P"
          "3. 风管穿越防火分区、机房隔墙及变形缝处均按图设置 70℃ 防火阀或 280℃ 排烟防火阀，阀体距墙表面不应大于 200mm，并设独立支吊架。\\P"
          "\\P"
          "三、空调及采暖水管系统\\P"
          "1. 管径 DN<=50 采用镀锌钢管丝扣连接；DN>=65 采用无缝钢管焊接或沟槽连接；冷凝水管采用镀锌钢管或 UPVC 管，坡度 i>=0.01。\\P"
          "2. 空调供回水管道坡度不应小于 0.002，最高点设自动排气阀，最低点设泄水阀。\\P"
          "3. 空调冷热水管及冷凝水管采用 B1 级难燃闭孔橡塑绝热材料保温，穿墙及楼板保温层连续不断开。\\P"
          "\\P"
          "四、管道试压、冲洗与验收\\P"
          "1. 空调冷热水系统水压试验压力为工作压力的 1.5 倍且不小于 0.6MPa，稳压 10min 压降 <=0.02MPa，外观检查无渗漏为合格。\\P"
          "2. 冷凝水管道须做满水及通水试验，排水畅通无渗漏。\\P"
          "3. 防排烟系统安装完毕须进行单机试运转及消防联动调试，风量、风速、余压值符合设计及规范要求。"
        )
      )
      (hvac:make-mtext (hvac:3d0 pt) txt (* 3.0 sc) (* 160.0 sc) lay 1 nil)
      (princ "\n[SJSM] 国标暖通空调设计与施工总说明已生成。")
    )
  )
  (hvac:end-cmd)
)

(princ)
