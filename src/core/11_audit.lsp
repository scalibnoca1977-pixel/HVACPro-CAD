;;; ============================================================================
;;; HVACPro - 11_audit.lsp
;;; 管道井多楼层对齐校核、重管重线检测与预留洞口提资表模块 (3个核心命令)
;;; 命令: GJJC(管井对齐与风速校核), CGJC(重管重线检测), TZKD(预留洞口提资表)
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 命令 55: GJJC - 多楼层管道井对齐偏心校核与风井风速验算 (对标董师傅设计助手)
;; ----------------------------------------------------------------------------

(defun c:GJJC (/ mode ref-b ref-s cur-b cur-s dx dy err w d q mat area vel vlim ok pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Align Velocity")
  (setq mode (getkword "\n管井校核项 [多楼层轴网对齐检验(Align)/风井净断面与风速校核(Velocity)] <Velocity>: "))
  (if (null mode) (setq mode "Velocity"))
  (if (= mode "Align")
    (progn
      (setq ref-b (getpoint "\n1. 点选基准层(如首层)公共轴网交点: "))
      (if ref-b (setq ref-s (getpoint ref-b "\n2. 点选基准层管井角点: ")))
      (if ref-s (setq cur-b (getpoint "\n3. 点选核对层(如标准层)相同轴网交点: ")))
      (if cur-b (setq cur-s (getpoint cur-b "\n4. 点选核对层同一管井角点: ")))
      (if (and ref-b ref-s cur-b cur-s)
        (progn
          (setq dx (- (- (car cur-s) (car cur-b)) (- (car ref-s) (car ref-b)))
                dy (- (- (cadr cur-s) (cadr cur-b)) (- (cadr ref-s) (cadr ref-b))))
          (setq err (sqrt (+ (* dx dx) (* dy dy))))
          (princ (strcat "\n[GJJC] 管井上下层相对偏差: dX=" (hvac:num-str dx 1)
                         "mm, dY=" (hvac:num-str dy 1) "mm, 合偏差=" (hvac:num-str err 1) "mm -> "
                         (if (<= err 20.0) "对齐合格!" "存在错位，请核对建筑图!")))
          (if (> err 20.0)
            (progn
              (hvac:ensure-layer "H-AUDIT" 1 "DASHED" 30)
              (hvac:make-circle (hvac:3d0 cur-s) (* 6.0 (float *hvac-scale*)) "H-AUDIT" nil)
              (hvac:make-text (hvac:3d0 cur-s) (strcat "管井错位 " (hvac:num-str err 0) "mm!")
                              (hvac:th) 0.0 "H-AUDIT" "C" nil)
            )
          )
        )
      )
    )
    (progn
      (setq w (cond ((getreal "\n管井净宽 W(mm) <1200>: ")) (1200.0)))
      (setq d (cond ((getreal "\n管井净深 D(mm) <800>: ")) (800.0)))
      (setq q (cond ((getreal "\n管井总设计风量 Q(m3/h) <30000>: ")) (30000.0)))
      (initget "Metal Masonry")
      (setq mat (getkword "\n井道内风道做法 [金属内衬风管(Metal <=20m/s)/土建风井(Masonry <=15m/s)] <Metal>: "))
      (if (null mat) (setq mat "Metal"))
      ;; 考虑井内风管净缩尺(每边留施工余量100mm)或土建抹灰净断面
      (setq area (if (= mat "Metal")
                   (* (/ (max 100.0 (- w 200.0)) 1000.0) (/ (max 100.0 (- d 200.0)) 1000.0))
                   (* (/ w 1000.0) (/ d 1000.0))))
      (setq vel (/ (/ q 3600.0) area))
      (setq vlim (if (= mat "Metal") 20.0 15.0))
      (setq ok (if (<= vel vlim) "满足规范" "风速超限!请加大管井"))
      (princ (strcat "\n[GJJC] 管井 " (itoa (fix w)) "x" (itoa (fix d))
                     " | 有效净面积=" (hvac:num-str area 2) "m2 | 风速="
                     (hvac:num-str vel 2) "m/s (限值<=" (itoa (fix vlim)) "m/s) -> " ok))
      (if (setq pt (getpoint "\n点选插入管井风速校核表位置 [回车跳过]: "))
        (hvac:draw-table pt "风井断面与风速校核表 (GB 51251-2017)"
          '("井道净尺寸" "做法" "有效面积m2" "设计风量m3/h" "计算风速m/s" "限值m/s" "结论")
          '(24 18 22 24 22 18 24)
          (list (list (strcat (itoa (fix w)) "x" (itoa (fix d)))
                      (if (= mat "Metal") "金属内管" "土建抹灰")
                      (hvac:num-str area 2) (itoa (fix q))
                      (hvac:num-str vel 2) (itoa (fix vlim)) ok))
          "H-TABLE")
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 56: CGJC - 重管 / 重线检测与高亮标记 (同时支持 LINE 与 LWPOLYLINE 管线!)
;; ----------------------------------------------------------------------------

(defun hvac:line-same-p (p1 p2 q1 q2 tol)
  (or (and (<= (distance p1 q1) tol) (<= (distance p2 q2) tol))
      (and (<= (distance p1 q2) tol) (<= (distance p2 q1) tol)))
)

(defun hvac:pts-match-p (a b tol / n i ok-f ok-r)
  (setq n (length a))
  (if (/= n (length b))
    nil
    (progn
      (setq i 0 ok-f T ok-r T)
      (while (< i n)
        (if (> (distance (nth i a) (nth i b)) tol) (setq ok-f nil))
        (if (> (distance (nth i a) (nth (- n 1 i) b)) tol) (setq ok-r nil))
        (setq i (1+ i))
      )
      (or ok-f ok-r)
    )
  )
)

(defun hvac:ent-pts-for-dup (ent / ed etype)
  (setq ed (entget ent) etype (cdr (assoc 0 ed)))
  (cond
    ((= etype "LINE")
     (list (hvac:2d (cdr (assoc 10 ed))) (hvac:2d (cdr (assoc 11 ed))))
    )
    ((= etype "LWPOLYLINE")
     (hvac:lwpoly-verts ent)
    )
    (T nil)
  )
)

(defun c:CGJC (/ ss tol del-ans n i j e1 e2 pts1 pts2 dup-list dup-cnt lay r mid)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq tol (cond ((getreal "\n重合判定容差(mm) <5.0>: ")) (5.0)))
  (initget "Mark Delete")
  (setq del-ans (getkword "\n检测到重管/重线时 [仅红圈高亮标记(Mark)/自动删除重复项(Delete)] <Mark>: "))
  (if (null del-ans) (setq del-ans "Mark"))
  (princ "\n请框选要检测重管重线的范围 (同时支持 LINE 与 LWPOLYLINE 水管/风管): ")
  (setq ss (ssget '((0 . "LINE,LWPOLYLINE"))))
  (if ss
    (progn
      (setq n (sslength ss) i 0 dup-list nil dup-cnt 0)
      (setq lay (hvac:ensure-layer "H-AUDIT" 1 "DASHED" 30))
      (setq r (* 4.0 (float *hvac-scale*)))
      (while (< i n)
        (setq e1 (ssname ss i))
        (if (not (member e1 dup-list))
          (progn
            (setq pts1 (hvac:ent-pts-for-dup e1))
            (if (>= (length pts1) 2)
              (progn
                (setq j (1+ i))
                (while (< j n)
                  (setq e2 (ssname ss j))
                  (if (not (member e2 dup-list))
                    (progn
                      (setq pts2 (hvac:ent-pts-for-dup e2))
                      (if (and (>= (length pts2) 2) (hvac:pts-match-p pts1 pts2 tol))
                        (progn
                          (setq dup-list (cons e2 dup-list))
                          (setq dup-cnt (1+ dup-cnt))
                          (setq mid (hvac:midpt (nth 0 pts1) (nth 1 pts1)))
                          (if (= del-ans "Delete")
                            (entdel e2)
                            (hvac:make-circle mid r lay nil)
                          )
                        )
                      )
                    )
                  )
                  (setq j (1+ j))
                )
              )
            )
          )
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[CGJC] 检测完毕: 共发现 " (itoa dup-cnt) " 条重合管线 (LINE/LWPOLYLINE)"
                     (if (= del-ans "Delete") "，已自动清理。" "，已在 H-AUDIT 图层用红色虚线圆高亮标记。")))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 57: TZKD - 预留洞口与穿墙套管提资汇总表自动生成 (CAD表 + CSV)
;; ----------------------------------------------------------------------------

(defun c:TZKD (/ ss i ent xd sub flr spec el key acc cur-cnt rows idx parts pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选提资统计范围 (回车统计全图由 SGTG 创建的预留洞口与套管): ")
  (setq ss (ssget))
  (if (null ss) (setq ss (ssget "X")))
  (if ss
    (progn
      (setq acc nil i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) xd (hvac:xdata-get ent))
        (if (and xd (= (hvac:alist-get "TYPE" xd "") "OPEN"))
          (progn
            (setq flr  (hvac:alist-get "FLR" xd "1F")
                  sub  (hvac:alist-get "SUB" xd "DUCT_OPEN")
                  spec (hvac:alist-get "SPEC" xd "-")
                  el   (hvac:alist-get "EL" xd "3.20"))
            (setq sub (cond
                        ((= sub "DUCT_OPEN") "风管预留洞口")
                        ((= sub "RigidFlex") "防水套管")
                        (T                   "普通钢套管")
                      ))
            (setq key (strcat flr "|" sub "|" spec "|H+" el))
            (setq cur-cnt (hvac:alist-get key acc 0))
            (setq acc (hvac:alist-set key (1+ cur-cnt) acc))
          )
        )
        (setq i (1+ i))
      )
      (if (null acc)
        (princ "\n[TZKD] 未检测到预留洞口/套管对象，请先用 SGTG 命令布置。")
        (progn
          (setq rows nil idx 1)
          (foreach pair acc
            (setq parts (hvac:str-split (car pair) "|"))
            (setq rows (append rows
                         (list (list (itoa idx) (nth 0 parts) (nth 1 parts) (nth 2 parts)
                                     (nth 3 parts) (itoa (cdr pair)) "预留/预埋"))))
            (setq idx (1+ idx))
          )
          (princ (strcat "\n[TZKD] 洞口提资汇总完成，共 " (itoa (length rows)) " 类洞口/套管。"))
          (if (setq pt (getpoint "\n点选插入预留洞口提资表位置 [回车跳过]: "))
            (hvac:draw-table pt "暖通专业结构预留洞口及套管提资表"
              '("序号" "楼层" "类别" "洞口/套管尺寸" "中心标高" "数量" "备注")
              '(12 16 26 28 22 14 22) rows "H-TABLE")
          )
          (initget "Yes No")
          (if (= (getkword "\n是否导出提资 CSV 给建筑/结构专业? [Yes/No] <No>: ") "Yes")
            (if (setq csv-p (getfiled "导出预留洞口提资表" "暖通预留洞口提资表.csv" "csv" 1))
              (progn
                (hvac:write-csv csv-p '("序号" "楼层" "类别" "洞口/套管尺寸" "中心标高" "数量" "备注") rows)
                (princ (strcat "\n[TZKD] 已导出提资表: " csv-p))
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
