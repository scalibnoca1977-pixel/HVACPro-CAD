;;; ============================================================================
;;; GeekLab 暖通社 - 18_underlay_diff.lsp
;;; 模块 01: 建筑底图深度处理、轴网识别、新旧底图智能对比与外部参照修复 (6个命令)
;;; 命令: DTQL(底图一键清理), DTWZS(批删无用文字标注), ZWSB(自动识别建筑轴网),
;;;       DTDB(新旧建筑底图智能对比与变更区域高亮), DTTH(一键替换建筑底图),
;;;       XRFX(外部参照路径批量检测与修复)
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 内部几何签名与变更对比算法 (纯标准 AutoLISP，可由单元测试直接验证)
;; ----------------------------------------------------------------------------

(defun hvac:diff-qnum (v tol)
  ;; 按容差 tol (mm) 量化坐标，避免图纸微米级浮点误差造成误报
  (itoa (fix (hvac:round (/ (float v) (max 1.0 (float tol))))))
)

(defun hvac:diff-sig-line (p1 p2 tol / x1 y1 x2 y2 s1 s2)
  ;; 规范化无向线段签名 (端点自动字典序归一，与绘制方向无关)
  (setq x1 (hvac:diff-qnum (car p1) tol)  y1 (hvac:diff-qnum (cadr p1) tol)
        x2 (hvac:diff-qnum (car p2) tol)  y2 (hvac:diff-qnum (cadr p2) tol)
        s1 (strcat x1 "," y1)
        s2 (strcat x2 "," y2))
  (if (<= s1 s2)
    (strcat "L:" s1 "-" s2)
    (strcat "L:" s2 "-" s1)
  )
)

(defun hvac:diff-sig-ent (ent orig tol / ed etype ox oy p1 p2 pts p segs s cen r txt)
  ;; 为图元生成相对原点 orig 的几何签名，返回 (sig-str center-pt text-or-nil)
  (setq ed (entget ent) etype (cdr (assoc 0 ed))
        ox (car orig) oy (cadr orig))
  (cond
    ((= etype "LINE")
     (setq p1 (cdr (assoc 10 ed)) p2 (cdr (assoc 11 ed)))
     (list
       (hvac:diff-sig-line
         (list (- (car p1) ox) (- (cadr p1) oy))
         (list (- (car p2) ox) (- (cadr p2) oy))
         tol)
       (hvac:midpt p1 p2)
       nil
     )
    )
    ((= etype "LWPOLYLINE")
     (setq pts (hvac:lwpoly-verts ent) s "P:")
     (foreach p pts
       (setq s (strcat s (hvac:diff-qnum (- (car p) ox) tol) ","
                       (hvac:diff-qnum (- (cadr p) oy) tol) ";"))
     )
     (list s (hvac:poly-centroid pts) nil)
    )
    ((or (= etype "CIRCLE") (= etype "ARC"))
     (setq cen (cdr (assoc 10 ed)) r (cdr (assoc 40 ed)))
     (list
       (strcat (substr etype 1 1) ":"
               (hvac:diff-qnum (- (car cen) ox) tol) ","
               (hvac:diff-qnum (- (cadr cen) oy) tol) ":"
               (hvac:diff-qnum r tol))
       (hvac:3d0 cen)
       nil
     )
    )
    ((= etype "INSERT")
     (setq cen (cdr (assoc 10 ed)))
     (list
       (strcat "B:" (strcase (cdr (assoc 2 ed))) ":"
               (hvac:diff-qnum (- (car cen) ox) tol) ","
               (hvac:diff-qnum (- (cadr cen) oy) tol))
       (hvac:3d0 cen)
       nil
     )
    )
    ((or (= etype "TEXT") (= etype "MTEXT"))
     (setq cen (hvac:ent-center ent) txt (hvac:ent-text-str ent))
     (list
       (strcat "T:" (hvac:diff-qnum (- (car cen) ox) (* tol 4.0)) ","
               (hvac:diff-qnum (- (cadr cen) oy) (* tol 4.0)) ":" txt)
       cen
       txt
     )
    )
    (T nil)
  )
)

(defun hvac:diff-compare-sigs (old-sigs new-sigs / added deleted unchanged s)
  ;; 纯函数比对两个签名列表: 返回 ((added-list) (deleted-list) (unchanged-count))
  (setq added nil deleted nil unchanged 0)
  (foreach s new-sigs
    (if (member s old-sigs)
      (setq unchanged (1+ unchanged))
      (setq added (cons s added))
    )
  )
  (foreach s old-sigs
    (if (not (member s new-sigs))
      (setq deleted (cons s deleted))
    )
  )
  (list (reverse added) (reverse deleted) unchanged)
)

(defun hvac:diff-draw-cloud-box (pt rad lay color label / sc r p1 p2)
  ;; 在变更位置绘制醒目的高亮警示框与说明标签
  (setq sc (if *hvac-scale* (float *hvac-scale*) 100.0)
        r (max rad (* 6.0 sc))
        p1 (list (- (car pt) r) (- (cadr pt) r))
        p2 (list (+ (car pt) r) (+ (cadr pt) r)))
  (hvac:ensure-layer lay color "DASHED" 35)
  (hvac:make-rect p1 p2 lay (* 0.5 sc) nil)
  (if (and label (> (strlen label) 0))
    (hvac:make-text (list (car p1) (+ (cadr p2) (* 1.5 sc))) label (* 2.8 sc) 0.0 lay "L" nil)
  )
)

;; ----------------------------------------------------------------------------
;; 命令 143: DTQL - 建筑底图一键深度清理 (去家具/填充/零长线/Z轴归零/深度Purge)
;; ----------------------------------------------------------------------------

(defun c:DTQL (/ del-hatch del-dim ss i ent ed etype lay cnt-h cnt-d cnt-z p1 p2)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n[DTQL] GeekLab 建筑底图一键深度清理 (自动保护 H-* 与 GL-* 暖通专业图层)")
  (initget "Yes No")
  (setq del-hatch (getkword "\n是否删除建筑非暖通填充 HATCH? [Yes/No] <Yes>: "))
  (if (null del-hatch) (setq del-hatch "Yes"))
  (initget "Yes No")
  (setq del-dim (getkword "\n是否删除建筑非暖通尺寸标注 DIMENSION/LEADER? [Yes/No] <No>: "))
  (if (null del-dim) (setq del-dim "No"))
  (setq cnt-h 0 cnt-d 0 cnt-z 0)

  (if (and (= del-hatch "Yes") (setq ss (ssget "X" '((0 . "HATCH")))))
    (progn
      (setq i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) lay (strcase (cdr (assoc 8 (entget ent)))))
        (if (and (/= (substr lay 1 2) "H-") (/= (substr lay 1 3) "GL-"))
          (progn (entdel ent) (setq cnt-h (1+ cnt-h)))
        )
        (setq i (1+ i))
      )
    )
  )

  (if (and (= del-dim "Yes") (setq ss (ssget "X" '((0 . "DIMENSION,LEADER,MULTILEADER")))))
    (progn
      (setq i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) lay (strcase (cdr (assoc 8 (entget ent)))))
        (if (and (/= (substr lay 1 2) "H-") (/= (substr lay 1 3) "GL-"))
          (progn (entdel ent) (setq cnt-d (1+ cnt-d)))
        )
        (setq i (1+ i))
      )
    )
  )

  ;; 清理零长度退化线段
  (if (setq ss (ssget "X" '((0 . "LINE"))))
    (progn
      (setq i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent)
              p1 (cdr (assoc 10 ed)) p2 (cdr (assoc 11 ed)))
        (if (< (distance p1 p2) 1e-4)
          (progn (entdel ent) (setq cnt-z (1+ cnt-z)))
        )
        (setq i (1+ i))
      )
    )
  )

  ;; 深度清理无用定义
  (command "_.-PURGE" "_A" "*" "_N")
  (command "_.-PURGE" "_R" "*" "_N")
  (princ (strcat "\n[DTQL] 底图清理完成: 删除建筑填充 " (itoa cnt-h)
                 " 个 | 建筑标注 " (itoa cnt-d)
                 " 个 | 零长线段 " (itoa cnt-z)
                 " 条 | 已执行全量 Purge。"))
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 144: DTWZS - 批量删除无用建筑文字、标注与家具图块 (自动保护暖通图层)
;; ----------------------------------------------------------------------------

(defun c:DTWZS (/ mode ss i ent ed etype lay txt kw cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Dim TextAll Keyword Furn")
  (setq mode (getkword "\n清理类型 [标注(Dim)/非暖通文字(TextAll)/按关键词删文字(Keyword)/常见家具块(Furn)] <Dim>: "))
  (if (null mode) (setq mode "Dim"))
  (setq cnt 0)
  (cond
    ((= mode "Dim")
     (princ "\n框选范围 (回车全图清理非 H-* 图层标注): ")
     (setq ss (ssget '((0 . "DIMENSION,LEADER,MULTILEADER"))))
     (if (null ss) (setq ss (ssget "X" '((0 . "DIMENSION,LEADER,MULTILEADER")))))
     (if ss
       (progn
         (setq i 0)
         (while (< i (sslength ss))
           (setq ent (ssname ss i) lay (strcase (cdr (assoc 8 (entget ent)))))
           (if (and (/= (substr lay 1 2) "H-") (/= (substr lay 1 3) "GL-"))
             (progn (entdel ent) (setq cnt (1+ cnt)))
           )
           (setq i (1+ i))
         )
       )
     )
    )
    ((= mode "TextAll")
     (princ "\n请框选要删除文字的区域 (自动跳过 H-* 与 GL-* 暖通图层): ")
     (if (setq ss (ssget '((0 . "TEXT,MTEXT"))))
       (progn
         (setq i 0)
         (while (< i (sslength ss))
           (setq ent (ssname ss i) lay (strcase (cdr (assoc 8 (entget ent)))))
           (if (and (/= (substr lay 1 2) "H-") (/= (substr lay 1 3) "GL-"))
             (progn (entdel ent) (setq cnt (1+ cnt)))
           )
           (setq i (1+ i))
         )
       )
     )
    )
    ((= mode "Keyword")
     (setq kw (getstring T "\n输入要批量删除的文字关键词 (如 标高/索引/大样/家具): "))
     (if (and kw (> (strlen kw) 0))
       (progn
         (princ "\n框选范围 (回车全图): ")
         (setq ss (ssget '((0 . "TEXT,MTEXT"))))
         (if (null ss) (setq ss (ssget "X" '((0 . "TEXT,MTEXT")))))
         (if ss
           (progn
             (setq i 0)
             (while (< i (sslength ss))
               (setq ent (ssname ss i) lay (strcase (cdr (assoc 8 (entget ent))))
                     txt (hvac:ent-text-str ent))
               (if (and (/= (substr lay 1 2) "H-") (/= (substr lay 1 3) "GL-")
                        (hvac:str-ipos kw txt))
                 (progn (entdel ent) (setq cnt (1+ cnt)))
               )
               (setq i (1+ i))
             )
           )
         )
       )
     )
    )
    ((= mode "Furn")
     (princ "\n框选范围 (回车全图清理常见建筑家具/洁具/绿化图层图块): ")
     (setq ss (ssget '((0 . "INSERT"))))
     (if (null ss) (setq ss (ssget "X" '((0 . "INSERT")))))
     (if ss
       (progn
         (setq i 0)
         (while (< i (sslength ss))
           (setq ent (ssname ss i) ed (entget ent)
                 lay (strcase (cdr (assoc 8 ed)))
                 txt (strcase (cdr (assoc 2 ed))))
           (if (and (/= (substr lay 1 2) "H-") (/= (substr lay 1 3) "GL-")
                    (or (hvac:str-ipos "FURN" lay) (hvac:str-ipos "家具" lay)
                        (hvac:str-ipos "EQUIP" lay) (hvac:str-ipos "PLANT" lay)
                        (hvac:str-ipos "DESK" txt) (hvac:str-ipos "CHAIR" txt)
                        (hvac:str-ipos "SOFA" txt) (hvac:str-ipos "BED" txt)
                        (hvac:str-ipos "TREE" txt) (hvac:str-ipos "CAR" txt)))
             (progn (entdel ent) (setq cnt (1+ cnt)))
           )
           (setq i (1+ i))
         )
       )
     )
    )
  )
  (princ (strcat "\n[DTWZS] 已批量删除 " (itoa cnt) " 个无用底图对象 (暖通专业图层已受保护)。"))
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 145: ZWSB - 自动识别建筑轴网 (提取水平/竖向轴线、开间进深与表格导出)
;; ----------------------------------------------------------------------------

(defun c:ZWSB (/ ss i ent ed p1 p2 lay lt dx dy ang h-ys v-xs
                 h-sorted v-sorted prev cur h-uniq v-uniq rows idx sp pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n[ZWSB] 请框选建筑轴网区域 (回车自动扫描全图 AXIS/DOTE/中心线图层): ")
  (setq ss (ssget '((0 . "LINE"))))
  (if (null ss) (setq ss (ssget "X" '((0 . "LINE")))))
  (if ss
    (progn
      (setq h-ys nil v-xs nil i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent)
              lay (strcase (cdr (assoc 8 ed)))
              lt  (strcase (if (cdr (assoc 6 ed)) (cdr (assoc 6 ed)) ""))
              p1  (cdr (assoc 10 ed)) p2 (cdr (assoc 11 ed)))
        ;; 识别轴网特征: 长度 >= 2000mm 且在轴线层/中心线型/正交方向
        (if (and (>= (distance (hvac:2d p1) (hvac:2d p2)) 2000.0)
                 (or (hvac:str-ipos "AXIS" lay) (hvac:str-ipos "DOTE" lay)
                     (hvac:str-ipos "GRID" lay) (hvac:str-ipos "轴" lay)
                     (hvac:str-ipos "CENTER" lt) (hvac:str-ipos "DASH" lt)))
          (progn
            (setq dx (abs (- (car p2) (car p1)))
                  dy (abs (- (cadr p2) (cadr p1))))
            (cond
              ((< dy 10.0) (setq h-ys (cons (cons (* 0.5 (+ (cadr p1) (cadr p2))) ent) h-ys)))
              ((< dx 10.0) (setq v-xs (cons (cons (* 0.5 (+ (car p1) (car p2))) ent) v-xs)))
            )
          )
        )
        (setq i (1+ i))
      )
      ;; 排序并按 50mm 容差去重合并同轴多段线
      (setq h-sorted (hvac:sort-by-num h-ys T)
            v-sorted (hvac:sort-by-num v-xs T)
            h-uniq nil v-uniq nil prev nil)
      (foreach cur h-sorted
        (if (or (null prev) (> (abs (- (car cur) prev)) 50.0))
          (setq h-uniq (append h-uniq (list (car cur))) prev (car cur))
        )
      )
      (setq prev nil)
      (foreach cur v-sorted
        (if (or (null prev) (> (abs (- (car cur) prev)) 50.0))
          (setq v-uniq (append v-uniq (list (car cur))) prev (car cur))
        )
      )
      (princ (strcat "\n[ZWSB] 轴网识别结果: 竖向轴线(开间方向) " (itoa (length v-uniq))
                     " 条 | 水平轴线(进深方向) " (itoa (length h-uniq)) " 条。"))
      (if (or (>= (length v-uniq) 2) (>= (length h-uniq) 2))
        (progn
          (setq rows nil idx 1)
          (while (< idx (length v-uniq))
            (setq sp (- (nth idx v-uniq) (nth (1- idx) v-uniq)))
            (setq rows (append rows (list (list (strcat "开间-" (itoa idx))
                                                (strcat (itoa idx) "-" (itoa (1+ idx)))
                                                (hvac:num-str sp 0)
                                                (hvac:num-str (/ sp 1000.0) 2)))))
            (setq idx (1+ idx))
          )
          (setq idx 1)
          (while (< idx (length h-uniq))
            (setq sp (- (nth idx h-uniq) (nth (1- idx) h-uniq)))
            (setq rows (append rows (list (list (strcat "进深-" (itoa idx))
                                                (strcat (chr (+ 64 idx)) "-" (chr (+ 65 idx)))
                                                (hvac:num-str sp 0)
                                                (hvac:num-str (/ sp 1000.0) 2)))))
            (setq idx (1+ idx))
          )
          (if (setq pt (getpoint "\n点选插入建筑轴网开间/进深识别表 [回车跳过]: "))
            (hvac:draw-table pt "建筑轴网识别与柱网尺寸表 (GeekLab ZWSB)"
              '("方向" "跨号" "轴距(mm)" "轴距(m)") '(22 18 22 18) rows "GL-GRID")
          )
          (initget "Yes No")
          (if (= (getkword "\n是否导出轴网数据到 Excel CSV? [Yes/No] <No>: ") "Yes")
            (if (setq csv-p (getfiled "导出建筑轴网表 (CSV)" "GeekLab_建筑轴网表.csv" "csv" 1))
              (hvac:write-csv csv-p '("方向" "跨号" "轴距mm" "轴距m") rows)
            )
          )
        )
        (princ "\n[ZWSB] 提示: 未识别到足够轴线，请确认轴线所在图层含 AXIS/DOTE/GRID/轴 或线型为 CENTER。")
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 146: DTDB - 新旧建筑底图智能对比与变更区域高亮 (GeekLab 核心特色功能!)
;; ----------------------------------------------------------------------------

(defun c:DTDB (/ tol ss-old ss-new pt-old pt-new i ent info item
                 old-sigs new-sigs old-map new-map res added deleted same-cnt
                 sig pt-chg cnt-add cnt-del cnt-txt-chg rows ins-pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n====================================================================")
  (princ "\n[DTDB] GeekLab 新旧建筑底图智能对比与变更区域高亮")
  (princ "\n       绿色 = 新版新增墙体/门窗/房间 | 红色 = 旧版已删除 | 灰色 = 无变化")
  (princ "\n====================================================================")
  (setq tol (cond ((getreal "\n坐标比对容差(mm, 建议 5~20) <10>: ")) (10.0)))
  (if (< tol 1.0) (setq tol 1.0))

  (princ "\n[1/4] 请框选【旧版】建筑底图图元: ")
  (setq ss-old (ssget))
  (if ss-old
    (progn
      (setq pt-old (getpoint "\n[2/4] 请点选旧版底图的定位基准点(如左下角 1-A 轴交点): "))
      (if pt-old
        (progn
          (princ "\n[3/4] 请框选【新版】建筑底图图元: ")
          (setq ss-new (ssget))
          (if ss-new
            (progn
              (setq pt-new (getpoint "\n[4/4] 请点选新版底图对应的同一基准点(如 1-A 轴交点): "))
              (if pt-new
                (progn
                  (setq old-sigs nil new-sigs nil old-map nil new-map nil i 0)
                  (while (< i (sslength ss-old))
                    (setq ent (ssname ss-old i)
                          info (hvac:diff-sig-ent ent pt-old tol))
                    (if info
                      (setq old-sigs (cons (nth 0 info) old-sigs)
                            old-map  (cons (cons (nth 0 info) (list ent (nth 1 info) (nth 2 info))) old-map))
                    )
                    (setq i (1+ i))
                  )
                  (setq i 0)
                  (while (< i (sslength ss-new))
                    (setq ent (ssname ss-new i)
                          info (hvac:diff-sig-ent ent pt-new tol))
                    (if info
                      (setq new-sigs (cons (nth 0 info) new-sigs)
                            new-map  (cons (cons (nth 0 info) (list ent (nth 1 info) (nth 2 info))) new-map))
                    )
                    (setq i (1+ i))
                  )

                  ;; 执行规范化几何签名对比
                  (setq res (hvac:diff-compare-sigs old-sigs new-sigs)
                        added    (nth 0 res)
                        deleted  (nth 1 res)
                        same-cnt (nth 2 res))

                  (hvac:ensure-layer "GL-DIFF-ADD"  3 "Continuous" 35)
                  (hvac:ensure-layer "GL-DIFF-DEL"  1 "DASHED"     35)
                  (hvac:ensure-layer "GL-DIFF-SAME" 8 "Continuous" 13)
                  (hvac:ensure-layer "GL-DIFF-BOX"  2 "DASHED"     40)

                  ;; 将新版中无变化图元置灰，新增图元高亮绿色并绘制变更警示框
                  (setq cnt-add 0 cnt-del 0 cnt-txt-chg 0 rows nil)
                  (foreach item new-map
                    (setq sig (car item) ent (nth 0 (cdr item)) pt-chg (nth 1 (cdr item)))
                    (if (member sig added)
                      (progn
                        (setq cnt-add (1+ cnt-add))
                        (entmod (append (hvac:remove-group 62 (hvac:remove-group 8 (entget ent)))
                                        (list (cons 8 "GL-DIFF-ADD") (cons 62 3))))
                        (if (= (substr sig 1 2) "T:")
                          (progn
                            (setq cnt-txt-chg (1+ cnt-txt-chg))
                            (hvac:diff-draw-cloud-box pt-chg 600.0 "GL-DIFF-BOX" 2
                              (strcat "[新文字] " (if (nth 2 (cdr item)) (nth 2 (cdr item)) "")))
                          )
                          (if (<= cnt-add 60)
                            (hvac:diff-draw-cloud-box pt-chg 450.0 "GL-DIFF-BOX" 3 nil)
                          )
                        )
                        (if (<= (length rows) 80)
                          (setq rows (append rows (list (list (itoa (1+ (length rows))) "新增"
                                                              (substr sig 1 1)
                                                              (strcat (hvac:num-str (car pt-chg) 0) "," (hvac:num-str (cadr pt-chg) 0))
                                                              (if (nth 2 (cdr item)) (nth 2 (cdr item)) "几何构件新增")))))
                        )
                      )
                      (entmod (append (hvac:remove-group 62 (hvac:remove-group 8 (entget ent)))
                                      (list (cons 8 "GL-DIFF-SAME") (cons 62 8))))
                    )
                  )

                  ;; 将旧版中被删除的图元映射投影到新版坐标系并用红色标出!
                  (foreach item old-map
                    (setq sig (car item) ent (nth 0 (cdr item)) pt-chg (nth 1 (cdr item)))
                    (if (member sig deleted)
                      (progn
                        (setq cnt-del (1+ cnt-del))
                        (entmod (append (hvac:remove-group 62 (hvac:remove-group 8 (entget ent)))
                                        (list (cons 8 "GL-DIFF-DEL") (cons 62 1))))
                        ;; 将删除位置的坐标偏移至新版底图对应点画红色警示框
                        (setq pt-chg (list (+ (car pt-new) (- (car pt-chg) (car pt-old)))
                                           (+ (cadr pt-new) (- (cadr pt-chg) (cadr pt-old)))
                                           0.0))
                        (if (<= cnt-del 60)
                          (hvac:diff-draw-cloud-box pt-chg 500.0 "GL-DIFF-DEL" 1
                            (if (= (substr sig 1 2) "T:")
                              (strcat "[删文字] " (if (nth 2 (cdr item)) (nth 2 (cdr item)) ""))
                              nil))
                        )
                        (if (<= (length rows) 120)
                          (setq rows (append rows (list (list (itoa (1+ (length rows))) "删除"
                                                              (substr sig 1 1)
                                                              (strcat (hvac:num-str (car pt-chg) 0) "," (hvac:num-str (cadr pt-chg) 0))
                                                              (if (nth 2 (cdr item)) (nth 2 (cdr item)) "旧图构件已取消")))))
                        )
                      )
                    )
                  )

                  (princ (strcat "\n[DTDB] 底图对比完成: 无变化 " (itoa same-cnt)
                                 " 项 | 新增(绿) " (itoa cnt-add)
                                 " 项 (含文字变更 " (itoa cnt-txt-chg)
                                 " 处) | 删除(红) " (itoa cnt-del) " 项!"))
                  (if (and rows (setq ins-pt (getpoint "\n点选插入建筑底图变更汇总表 [回车跳过]: ")))
                    (hvac:draw-table ins-pt
                      (strcat "建筑底图变更对比清单 (新增:" (itoa cnt-add) " 删除:" (itoa cnt-del) ")")
                      '("序号" "类型" "类别" "新版坐标(X,Y)" "变更内容摘要")
                      '(10 12 10 30 38) rows "GL-DIFF-BOX")
                  )
                  (initget "Yes No")
                  (if (= (getkword "\n是否导出变更清单到 Excel CSV? [Yes/No] <No>: ") "Yes")
                    (if (setq csv-p (getfiled "导出底图变更清单 (CSV)" "GeekLab_底图变更对比.csv" "csv" 1))
                      (hvac:write-csv csv-p '("序号" "类型" "类别" "新版坐标" "变更内容") rows)
                    )
                  )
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
;; 命令 147: DTTH - 一键替换建筑底图 (删除旧底图并同基点载入新 DWG/DXF 并自动置灰)
;; ----------------------------------------------------------------------------

(defun c:DTTH (/ mode pick ent ed bname pt rot sx new-f ss i lay cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Block Layer")
  (setq mode (getkword "\n替换方式 [替换底图图块/外部参照(Block)/清理非暖通图层并插入新底图(Layer)] <Block>: "))
  (if (null mode) (setq mode "Block"))
  (cond
    ((= mode "Block")
     (if (setq pick (entsel "\n请点选旧版建筑底图图块 (INSERT): "))
       (progn
         (setq ent (car pick) ed (entget ent))
         (if (= (cdr (assoc 0 ed)) "INSERT")
           (progn
             (setq pt (cdr (assoc 10 ed))
                   sx (if (cdr (assoc 41 ed)) (cdr (assoc 41 ed)) 1.0)
                   rot (if (cdr (assoc 50 ed)) (hvac:rad2deg (cdr (assoc 50 ed))) 0.0)
                   bname (cdr (assoc 2 ed)))
             (if (setq new-f (getfiled "选择新版建筑底图 (DWG 或 DXF)" "" "dwg;dxf" 0))
               (progn
                 (entdel ent)
                 (hvac:ensure-layer "GL-ARCH-BASE" 8 "Continuous" 13)
                 (setvar "CLAYER" "GL-ARCH-BASE")
                 (hvac:osnap-off)
                 (command "_.-INSERT" new-f pt sx sx rot)
                 (hvac:osnap-restore)
                 (princ (strcat "\n[DTTH] 已用新底图替换旧块 [" bname "]，并保持原基点/比例/角度。建议执行 DTCL 一键灰显锁定。"))
               )
             )
           )
           (princ "\n[DTTH] 所选对象不是图块 (INSERT)，可改用 Layer 模式。")
         )
       )
     )
    )
    ((= mode "Layer")
     (setq pt (getpoint "\n请点选新底图插入基准点 <0,0>: "))
     (if (null pt) (setq pt '(0.0 0.0 0.0)))
     (if (setq new-f (getfiled "选择新版建筑底图 (DWG 或 DXF)" "" "dwg;dxf" 0))
       (progn
         (setq cnt 0)
         (if (setq ss (ssget "X"))
           (progn
             (setq i 0)
             (while (< i (sslength ss))
               (setq ent (ssname ss i) lay (strcase (cdr (assoc 8 (entget ent)))))
               (if (and (/= (substr lay 1 2) "H-") (/= (substr lay 1 3) "GL-"))
                 (progn (entdel ent) (setq cnt (1+ cnt)))
               )
               (setq i (1+ i))
             )
           )
         )
         (hvac:ensure-layer "GL-ARCH-BASE" 8 "Continuous" 13)
         (setvar "CLAYER" "GL-ARCH-BASE")
         (hvac:osnap-off)
         (command "_.-INSERT" new-f pt 1.0 1.0 0.0)
         (hvac:osnap-restore)
         (princ (strcat "\n[DTTH] 已清理旧底图 " (itoa cnt) " 个非暖通图元，并成功载入新建筑底图。"))
       )
     )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 148: XRFX - 外部参照 (XREF) 路径批量检测与一键修复
;; ----------------------------------------------------------------------------

(defun hvac:basename-of-path (path / norm i last-s)
  (setq norm (hvac:str-replace "\\" "/" (if path path ""))
        i 1 last-s 0)
  (while (<= i (strlen norm))
    (if (= (substr norm i 1) "/") (setq last-s i))
    (setq i (1+ i))
  )
  (if (> last-s 0) (substr norm (1+ last-s)) norm)
)

(defun c:XRFX (/ blk xrefs name flags path fname base-dir cand ok-cnt bad-cnt fix-cnt sample-f)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq xrefs nil blk (tblnext "BLOCK" T))
  (while blk
    (setq flags (if (cdr (assoc 70 blk)) (cdr (assoc 70 blk)) 0))
    ;; DXF 70 位 4 = 外部参照 (XREF)
    (if (= (logand flags 4) 4)
      (setq xrefs (cons (list (cdr (assoc 2 blk)) (if (cdr (assoc 1 blk)) (cdr (assoc 1 blk)) "")) xrefs))
    )
    (setq blk (tblnext "BLOCK"))
  )
  (if (null xrefs)
    (princ "\n[XRFX] 当前图纸未包含任何外部参照 (XREF)。")
    (progn
      (setq ok-cnt 0 bad-cnt 0 fix-cnt 0)
      (princ (strcat "\n[XRFX] 共检测到 " (itoa (length xrefs)) " 个外部参照:"))
      (foreach xr (reverse xrefs)
        (setq name (nth 0 xr) path (nth 1 xr))
        (if (and (> (strlen path) 0) (findfile path))
          (progn
            (setq ok-cnt (1+ ok-cnt))
            (princ (strcat "\n  [正常] " name " -> " path))
          )
          (progn
            (setq bad-cnt (1+ bad-cnt))
            (princ (strcat "\n  [丢失] " name " -> " path))
          )
        )
      )
      (if (> bad-cnt 0)
        (progn
          (princ "\n请选择存放新版外部参照 DWG 的目录中任意一个文件以批量重定向路径 [取消跳过]: ")
          (if (setq sample-f (getfiled "选择外部参照目录中的任意 DWG 文件" (getvar "DWGPREFIX") "dwg" 0))
            (progn
              (setq base-dir (hvac:dir-of-file sample-f))
              (foreach xr (reverse xrefs)
                (setq name (nth 0 xr) path (nth 1 xr)
                      fname (hvac:basename-of-path path)
                      cand (strcat base-dir fname))
                (if (and (not (findfile path)) (findfile cand))
                  (progn
                    (command "_.-XREF" "_P" name cand)
                    (setq fix-cnt (1+ fix-cnt))
                    (princ (strcat "\n  [已修复] " name " -> " cand))
                  )
                )
              )
              (if (> fix-cnt 0) (command "_.-XREF" "_R" "*"))
            )
          )
        )
      )
      (princ (strcat "\n[XRFX] 检查完成: 正常 " (itoa ok-cnt) " 个 | 丢失 " (itoa bad-cnt)
                     " 个 | 本次已修复 " (itoa fix-cnt) " 个。"))
    )
  )
  (hvac:end-cmd)
)

(princ)
