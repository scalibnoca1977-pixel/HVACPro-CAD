;;; ============================================================================
;;; GeekLab HVAC Community CAD Plugin v5.0.0 - Universal Drag-and-Drop Installer
;;; Pure 7-bit ASCII: drag into ANY AutoCAD / ZWCAD / GstarCAD / BricsCAD window.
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

(defun hvac-inst:strip-slash (p)
  (if (and p (> (strlen p) 0) (= (substr p (strlen p) 1) "/"))
    (substr p 1 (1- (strlen p)))
    p
  )
)

(defun hvac-inst:find-loader (/ cands appdata userprof dwgpre p found)
  (setq cands
    (list
      "HVACPro.bundle/Contents/HVACPro.lsp"
      "Contents/HVACPro.lsp"
      "HVACPro.lsp"
    )
  )
  (if (and (setq appdata (getenv "APPDATA")) (> (strlen appdata) 0))
    (setq cands
      (append cands
        (list
          (strcat (hvac-inst:norm appdata) "Autodesk/ApplicationPlugins/HVACPro.bundle/Contents/HVACPro.lsp")
          (strcat (hvac-inst:norm appdata) "HVACPro/HVACPro.bundle/Contents/HVACPro.lsp")
        )
      )
    )
  )
  (if (and (setq userprof (getenv "USERPROFILE")) (> (strlen userprof) 0))
    (setq cands
      (append cands
        (list
          (strcat (hvac-inst:norm userprof) "Desktop/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/HVACPro.lsp")
          (strcat (hvac-inst:norm userprof) "Desktop/HVACPro_CAD_Plugin/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/HVACPro.lsp")
          (strcat (hvac-inst:norm userprof) "Desktop/HVACPro.bundle/Contents/HVACPro.lsp")
          (strcat (hvac-inst:norm userprof) "Downloads/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/HVACPro.lsp")
          (strcat (hvac-inst:norm userprof) "Downloads/HVACPro_CAD_Plugin/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/HVACPro.lsp")
          (strcat (hvac-inst:norm userprof) "Downloads/HVACPro.bundle/Contents/HVACPro.lsp")
          (strcat (hvac-inst:norm userprof) "OneDrive/Desktop/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/HVACPro.lsp")
          (strcat (hvac-inst:norm userprof) "OneDrive/Desktop/HVACPro.bundle/Contents/HVACPro.lsp")
        )
      )
    )
  )
  (if (and (setq dwgpre (getvar "DWGPREFIX")) (> (strlen dwgpre) 0))
    (setq cands
      (append cands
        (list
          (strcat (hvac-inst:norm dwgpre) "HVACPro.bundle/Contents/HVACPro.lsp")
          (strcat (hvac-inst:norm dwgpre) "HVACPro_CAD_Plugin/HVACPro.bundle/Contents/HVACPro.lsp")
        )
      )
    )
  )
  (setq found nil)
  (foreach p cands
    (if (and (null found) (findfile p))
      (setq found (findfile p))
    )
  )
  found
)

(defun hvac-inst:append-acaddoc (dir loader-path / supp-path doc-path f line exists)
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
              (write-line (strcat "(setq *hvac-root* \"" dir "\")") f)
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

(defun hvac-inst:run (/ loader dir ans def-dir userprof)
  (setq loader (hvac-inst:find-loader))
  (if (null loader)
    (progn
      (setq def-dir "")
      (if (and (setq userprof (getenv "USERPROFILE")) (> (strlen userprof) 0))
        (setq def-dir (strcat (hvac-inst:norm userprof) "Desktop/"))
      )
      (princ "\n[HVACPro] Please locate HVACPro.bundle/Contents/HVACPro.lsp ...")
      (setq loader (getfiled "Select HVACPro.bundle/Contents/HVACPro.lsp" def-dir "lsp" 0))
    )
  )
  (if loader
    (progn
      (setq loader (hvac-inst:strip-slash (hvac-inst:norm loader)))
      (setq dir loader)
      (while (and (> (strlen dir) 0) (/= (substr dir (strlen dir) 1) "/"))
        (setq dir (substr dir 1 (1- (strlen dir))))
      )
      (setq *hvac-root* dir)
      (load loader)
      (if hvac:try-load-menu (hvac:try-load-menu))
      (if hvac:launch-panel (hvac:launch-panel))
      (initget "Yes No")
      (setq ans (getkword "\n[HVAC-DI] Enable automatic startup on future CAD sessions? [Yes/No] <Yes>: "))
      (if (or (null ans) (= ans "Yes"))
        (hvac-inst:append-acaddoc dir loader)
      )
      (princ "\n[HVAC-DI] Installation complete! Side panel opened (type HVPANEL or HV anytime).")
    )
    (princ "\n[HVAC-DI] Installation cancelled: HVACPro.lsp not found.")
  )
  (princ)
)

(hvac-inst:run)
(princ)
