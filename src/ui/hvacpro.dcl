// ============================================================================
// HVACPro - hvacpro.dcl
// 原生 CAD 对话框界面定义 (简洁工程风，兼容 AutoCAD 2004-2027+ / 中望 / 浩辰)
// ============================================================================

// 1. 主功能导航面板 (HV / HVAC)
hvac_main : dialog {
  label = "HVACPro 暖通设计工具箱 v1.0";
  : row {
    : boxed_column {
      label = "功能模块";
      : list_box {
        key = "lst_cat";
        width = 24;
        height = 14;
      }
    }
    : boxed_column {
      label = "命令列表 (双击或点执行)";
      : list_box {
        key = "lst_cmd";
        width = 44;
        height = 14;
      }
    }
  }
  : text {
    key = "txt_info";
    label = "";
  }
  : row {
    : button { key = "btn_run"; label = "执行选中命令"; is_default = true; width = 16; }
    : button { key = "btn_set"; label = "比例与设置(HVSET)"; width = 18; }
    : button { key = "btn_lay"; label = "初始化图层(HVLAY)"; width = 18; }
    : button { key = "cancel";  label = "关闭"; is_cancel = true; width = 10; }
  }
}

// 2. 全局比例与参数设置 (HVSET)
hvac_settings : dialog {
  label = "HVACPro 绘图比例与默认参数设置";
  : boxed_column {
    label = "出图比例与文字";
    : popup_list { key = "ed_scale_pop"; label = "常用比例 1:"; edit_width = 14; }
    : edit_box   { key = "ed_scale";     label = "自定义比例分母:"; edit_width = 12; }
    : edit_box   { key = "ed_texth";     label = "图纸打印字高(mm):"; edit_width = 12; }
  }
  : boxed_column {
    label = "风管与水管默认参数";
    : row {
      : edit_box { key = "ed_duct_w";  label = "默认风管宽W(mm):"; edit_width = 10; }
      : edit_box { key = "ed_duct_h";  label = "默认风管高H(mm):"; edit_width = 10; }
    }
    : row {
      : edit_box { key = "ed_duct_el"; label = "默认中心标高(m):"; edit_width = 10; }
      : edit_box { key = "ed_pipe_dn"; label = "默认水管DN(mm):";  edit_width = 10; }
    }
    : edit_box { key = "ed_pipe_gap"; label = "多管并行绘制间距(mm):"; edit_width = 10; }
  }
  ok_cancel;
}

// 3. 风管绘制参数面板 (FD)
hvac_duct_draw : dialog {
  label = "绘制双线风管 (FD)";
  : boxed_column {
    label = "系统与截面";
    : popup_list { key = "pop_sys"; label = "风管系统:"; edit_width = 24; }
    : radio_row {
      label = "风管断面形状";
      : radio_button { key = "rad_rect";  label = "矩形风管 (W x H)"; }
      : radio_button { key = "rad_round"; label = "圆形风管 (直径 D)"; }
    }
    : row {
      : edit_box { key = "ed_w"; label = "宽度W / 直径D(mm):"; edit_width = 10; }
      : edit_box { key = "ed_h"; label = "高度H(mm):";         edit_width = 10; }
    }
    : row {
      : edit_box { key = "ed_el";  label = "中心标高(m):"; edit_width = 10; }
      : edit_box { key = "ed_q";   label = "风量(m3/h):";  edit_width = 10; }
    }
    : edit_box { key = "ed_ins"; label = "保温厚度(mm, 0=不保温):"; edit_width = 10; }
  }
  : row {
    : toggle { key = "chk_cen"; label = "绘制风管中心线"; }
    : toggle { key = "chk_lbl"; label = "自动标注规格与标高"; }
  }
  ok_cancel;
}

// 4. 风口布置面板 (FK)
hvac_diffuser : dialog {
  label = "布置国标风口 (FK)";
  : boxed_column {
    label = "风口参数";
    : popup_list { key = "pop_dtype"; label = "风口类型:"; edit_width = 24; }
    : row {
      : edit_box { key = "ed_dw"; label = "宽度W/直径(mm):"; edit_width = 10; }
      : edit_box { key = "ed_dh"; label = "高度H(mm):";      edit_width = 10; }
    }
    : edit_box { key = "ed_dq"; label = "单口风量(m3/h):"; edit_width = 10; }
    : toggle   { key = "chk_dlbl"; label = "布置时自动标注规格风量"; }
  }
  ok_cancel;
}

// 5. 水管绘制面板 (SG)
hvac_pipe_draw : dialog {
  label = "绘制空调/采暖水管 (SG)";
  : boxed_column {
    label = "管道参数";
    : popup_list { key = "pop_psys"; label = "管路组合:"; edit_width = 28; }
    : row {
      : edit_box { key = "ed_pdn"; label = "公称管径 DN:"; edit_width = 10; }
      : edit_box { key = "ed_pel"; label = "管中心标高(m):"; edit_width = 10; }
    }
    : edit_box { key = "ed_pgap"; label = "并行管间距(mm):"; edit_width = 10; }
  }
  ok_cancel;
}

// 6. 风管水力计算器 (FLJS)
hvac_calc_duct : dialog {
  label = "风管水力计算与国标选型 (FLJS - GB 50243-2016)";
  : boxed_column {
    label = "输入参数";
    : row {
      : edit_box { key = "fl_q";    label = "风量 Q(m3/h):";   edit_width = 10; }
      : edit_box { key = "fl_vmax"; label = "控制风速(m/s):"; edit_width = 8;  }
    }
    : radio_row {
      : radio_button { key = "fl_rect";  label = "矩形风管"; }
      : radio_button { key = "fl_round"; label = "圆形风管"; }
    }
    : row {
      : edit_box { key = "fl_w"; label = "宽W/径D(mm):"; edit_width = 10; }
      : edit_box { key = "fl_h"; label = "高H(mm):";     edit_width = 10; }
    }
    : row {
      : edit_box { key = "fl_len";  label = "管段长(m):"; edit_width = 10; }
      : edit_box { key = "fl_zeta"; label = "局部阻系数:"; edit_width = 10; }
    }
    : popup_list { key = "fl_pcls"; label = "压力等级:"; edit_width = 24; }
  }
  : boxed_column {
    label = "计算结果";
    : text { key = "fl_out1"; label = ""; width = 56; }
    : text { key = "fl_out2"; label = ""; width = 56; }
    : text { key = "fl_out3"; label = ""; width = 56; }
  }
  : row {
    : button { key = "btn_auto";  label = "自动选截面"; width = 12; }
    : button { key = "btn_check"; label = "校核当前";   width = 11; }
    : button { key = "btn_apply"; label = "应用到FD";   width = 11; }
    : button { key = "btn_table"; label = "生成图面表"; width = 12; }
    : button { key = "cancel";    label = "关闭"; is_cancel = true; width = 8; }
  }
}

// 7. 水管水力计算器 (SLJS)
hvac_calc_pipe : dialog {
  label = "空调/采暖水管水力计算器 (SLJS)";
  : boxed_column {
    label = "负荷与管路参数";
    : row {
      : edit_box { key = "sl_kw";   label = "负荷 Q(kW,0按流量):"; edit_width = 10; }
      : edit_box { key = "sl_dt";   label = "温差 dT(℃):";        edit_width = 8;  }
    }
    : row {
      : edit_box { key = "sl_flow"; label = "流量 G(m3/h):"; edit_width = 10; }
      : edit_box { key = "sl_dn";   label = "公称管径 DN:";  edit_width = 8;  }
    }
    : row {
      : radio_row {
        label = "管材";
        : radio_button { key = "sl_steel";   label = "钢管"; }
        : radio_button { key = "sl_plastic"; label = "塑料管"; }
      }
      : radio_row {
        label = "水温";
        : radio_button { key = "sl_cold"; label = "冷水(7-12℃)"; }
        : radio_button { key = "sl_hot";  label = "热水(50℃)"; }
      }
    }
    : row {
      : edit_box { key = "sl_len";  label = "管段长(m):"; edit_width = 10; }
      : edit_box { key = "sl_zeta"; label = "局部阻系数:"; edit_width = 8; }
    }
  }
  : boxed_column {
    label = "水力计算结果";
    : text { key = "sl_out1"; label = ""; width = 58; }
    : text { key = "sl_out2"; label = ""; width = 58; }
  }
  : row {
    : button { key = "btn_auto";  label = "自动选DN";   width = 12; }
    : button { key = "btn_check"; label = "校核当前";   width = 11; }
    : button { key = "btn_apply"; label = "应用到SG";   width = 11; }
    : button { key = "btn_table"; label = "生成图面表"; width = 12; }
    : button { key = "cancel";    label = "关闭"; is_cancel = true; width = 8; }
  }
}

// 8. 房间冷热负荷与新风估算器 (FHJS)
hvac_calc_load : dialog {
  label = "房间冷热负荷与通风量估算 (FHJS - GB 50736)";
  : boxed_column {
    label = "房间参数";
    : popup_list { key = "fh_type"; label = "房间用途:"; edit_width = 24; }
    : row {
      : edit_box { key = "fh_area"; label = "房间面积(m2):"; edit_width = 10; }
      : edit_box { key = "fh_h";    label = "房间净高(m):";  edit_width = 10; }
    }
  }
  : boxed_column {
    label = "估算结果";
    : text { key = "fh_out1"; label = ""; width = 58; }
    : text { key = "fh_out2"; label = ""; width = 58; }
  }
  : row {
    : button { key = "btn_calc";  label = "重新计算";   width = 14; }
    : button { key = "btn_stamp"; label = "标注到图面"; width = 14; }
    : button { key = "cancel";    label = "关闭"; is_cancel = true; width = 10; }
  }
}

// 9. 湿空气焓湿图状态计算器 (HXJS)
hvac_calc_psychro : dialog {
  label = "湿空气焓湿图与处理过程计算 (HXJS)";
  : boxed_column {
    label = "状态点输入";
    : row {
      : edit_box { key = "hx_t1";  label = "初态干球t1(℃):"; edit_width = 8; }
      : edit_box { key = "hx_rh1"; label = "初态湿度RH1(%):"; edit_width = 8; }
    }
    : row {
      : edit_box { key = "hx_t2";  label = "终态干球t2(℃):"; edit_width = 8; }
      : edit_box { key = "hx_rh2"; label = "终态湿度RH2(%):"; edit_width = 8; }
    }
    : row {
      : edit_box { key = "hx_p"; label = "大气压(kPa):"; edit_width = 8; }
      : edit_box { key = "hx_q"; label = "处理风量(m3/h):"; edit_width = 10; }
    }
  }
  : boxed_column {
    label = "焓湿参数计算结果";
    : text { key = "hx_out1"; label = ""; width = 62; }
    : text { key = "hx_out2"; label = ""; width = 62; }
    : text { key = "hx_out3"; label = ""; width = 62; }
  }
  : row {
    : button { key = "btn_calc";  label = "计算状态点"; width = 14; }
    : button { key = "btn_table"; label = "生成图面表"; width = 14; }
    : button { key = "cancel";    label = "关闭"; is_cancel = true; width = 10; }
  }
}

// 10. 机械排烟计算器 (PYJS - GB 51251-2017)
hvac_calc_smoke : dialog {
  label = "机械排烟系统计算 (PYJS - GB 51251-2017)";
  : boxed_column {
    label = "防烟分区参数";
    : popup_list { key = "py_type"; label = "场所类型:"; edit_width = 24; }
    : row {
      : edit_box { key = "py_area"; label = "防烟分区面积(m2):"; edit_width = 10; }
      : edit_box { key = "py_h";    label = "空间净高 H(m):";    edit_width = 10; }
    }
    : row {
      : edit_box { key = "py_db";   label = "设计烟层厚db(m):"; edit_width = 10; }
      : edit_box { key = "py_ncnt"; label = "排烟口数量(个):";  edit_width = 10; }
    }
    : toggle { key = "py_wall"; label = "排烟口靠墙(<2De)或侧墙布置 (位置系数取 0.5)"; }
  }
  : boxed_column {
    label = "排烟计算与强条校核";
    : text { key = "py_out1"; label = ""; width = 62; }
    : text { key = "py_out2"; label = ""; width = 62; }
    : text { key = "py_out3"; label = ""; width = 62; }
  }
  : row {
    : button { key = "btn_calc"; label = "计算校核";   width = 12; }
    : button { key = "btn_tbl";  label = "插入图面表"; width = 12; }
    : button { key = "btn_csv";  label = "导出CSV";    width = 11; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 9; }
  }
}

// 11. 机械加压送风计算器 (JYJS - GB 51251-2017)
hvac_calc_press : dialog {
  label = "机械加压送风计算 (JYJS - GB 51251-2017)";
  : boxed_column {
    label = "防烟部位参数";
    : popup_list { key = "jy_mode"; label = "送风系统形式:"; edit_width = 34; }
    : row {
      : edit_box { key = "jy_h";   label = "负担高度(m):"; edit_width = 10; }
      : edit_box { key = "jy_flr"; label = "服务层数:";    edit_width = 10; }
    }
    : row {
      : edit_box { key = "jy_dw";  label = "疏散门宽(m):"; edit_width = 8; }
      : edit_box { key = "jy_dh";  label = "疏散门高(m):"; edit_width = 8; }
      : edit_box { key = "jy_dpf"; label = "单层门数:";    edit_width = 6; }
    }
  }
  : boxed_column {
    label = "加压送风量计算与查表校核";
    : text { key = "jy_out1"; label = ""; width = 64; }
    : text { key = "jy_out2"; label = ""; width = 64; }
    : text { key = "jy_out3"; label = ""; width = 64; }
  }
  : row {
    : button { key = "btn_calc"; label = "计算校核";   width = 12; }
    : button { key = "btn_tbl";  label = "插入图面表"; width = 12; }
    : button { key = "btn_csv";  label = "导出CSV";    width = 11; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 9; }
  }
}
