;;; ============================================================================
;;; HVACPro - Universal Drag-and-Drop Installer (Pure 7-bit ASCII)
;;; Drag this file directly into ANY AutoCAD / ZWCAD / GstarCAD / BricsCAD window.
;;; Compatible with AutoCAD 2004 - 2027+, AutoCAD LT 2024+, ZWCAD, GstarCAD.
;;; ============================================================================

(defun hvac-inst:norm (p / i res c len)
  (if (and p (= (type p) 'STR))
    (progn
      (setq i 1 len (strlen p) res "")
      (while (<= i len)
        (setq c (substr p i 1))
        (if (= c "\\") (setq c "/"))
        (setq res (strcat res c))
        (setq i (1+ i))
      )
      (if (and (> (strlen res) 0) (/= (substr res (strlen res) 1) "/"))
        (setq res (strcat res "/"))
      )
      res
    )
    ""
  )
)

(defun hvac-inst:find-loader (/ base p1 p2 p3)
  (setq p1 (findfile "HVACPro.bundle/Contents/HVACPro.lsp"))
  (setq p2 (findfile "Contents/HVACPro.lsp"))
  (setq p3 (findfile "HVACPro.lsp"))
  (cond
    (p1 p1)
    (p2 p2)
    (p3 p3)
    (T nil)
  )
)

(defun hvac-inst:append-acaddoc (loader-path / supp-path doc-path f line exists)
  (setq doc-path (findfile "acaddoc.lsp"))
  (if (null doc-path)
    (progn
      (setq supp-path (getvar "ROAMABLEROOTPREFIX"))
      (if (and supp-path (> (strlen supp-path) 0))
        (setq doc-path (strcat (hvac-inst:norm supp-path) "Support/acaddoc.lsp"))
      )
    )
  )
  (if doc-path
    (progn
      (setq exists nil)
      (if (findfile doc-path)
        (progn
          (setq f (open doc-path "r"))
          (if f
            (progn
              (while (setq line (read-line f))
                (if (wcmatch (strcase line) "*HVACPRO.LSP*")
                  (setq exists T)
                )
              )
              (close f)
            )
          )
        )
      )
      (if (not exists)
        (progn
          (setq f (open doc-path "a"))
          (if f
            (progn
              (write-line "" f)
              (write-line ";; HVACPro Auto-Loader" f)
              (write-line (strcat "(if (findfile \"" loader-path "\") (load \"" loader-path "\"))") f)
              (close f)
              (princ (strcat "\n[HVACPro] Registered auto-load in: " doc-path))
            )
          )
        )
        (princ (strcat "\n[HVACPro] Auto-load already registered in: " doc-path))
      )
    )
  )
)

(defun hvac-inst:run (/ loader dir ans)
  (setq loader (hvac-inst:find-loader))
  (if (null loader)
    (progn
      (princ "\n[HVACPro] Please select HVACPro.lsp inside HVACPro.bundle/Contents/...")
      (setq loader (getfiled "Select HVACPro.lsp" "" "lsp" 0))
    )
  )
  (if loader
    (progn
      (setq loader (hvac-inst:norm loader))
      ;; strip trailing slash for file path
      (if (= (substr loader (strlen loader) 1) "/")
        (setq loader (substr loader 1 (1- (strlen loader))))
      )
      ;; compute parent dir
      (setq dir loader)
      (while (and (> (strlen dir) 0) (/= (substr dir (strlen dir) 1) "/"))
        (setq dir (substr dir 1 (1- (strlen dir))))
      )
      (setq *hvac-root* dir)
      (load loader)
      (if hvac:try-load-menu (hvac:try-load-menu))
      (initget "Yes No")
      (setq ans (getkword "\n[HVACPro] Enable automatic startup on future CAD sessions? [Yes/No] <Yes>: "))
      (if (or (null ans) (= ans "Yes"))
        (hvac-inst:append-acaddoc loader)
      )
      (princ "\n[HVACPro] Installation complete! Type HV to open toolbox.")
    )
    (princ "\n[HVACPro] Installation cancelled: HVACPro.lsp not found.")
  )
  (princ)
)

(hvac-inst:run)
(princ)
