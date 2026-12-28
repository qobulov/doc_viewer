import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'platform.dart';

/// The icons of the buttons: Apple's on iOS, those of Material elsewhere.
abstract final class AppIcons {
  static IconData get more =>
      isIos ? CupertinoIcons.ellipsis : Icons.more_vert_rounded;
  static IconData get options =>
      isIos ? CupertinoIcons.ellipsis_circle : Icons.more_vert_rounded;
  static IconData get add => isIos ? CupertinoIcons.add : Icons.add_rounded;
  static IconData get arrowBack =>
      isIos ? CupertinoIcons.back : Icons.arrow_back_rounded;
  static IconData get arrowDownward =>
      isIos ? CupertinoIcons.arrow_down : Icons.arrow_downward_rounded;
  static IconData get arrowForward =>
      isIos ? CupertinoIcons.arrow_right : Icons.arrow_forward_rounded;
  static IconData get arrowUpward =>
      isIos ? CupertinoIcons.arrow_up : Icons.arrow_upward_rounded;
  static IconData get back10 =>
      isIos ? CupertinoIcons.gobackward_10 : Icons.replay_10_rounded;
  static IconData get cancel =>
      isIos ? CupertinoIcons.xmark_circle_fill : Icons.cancel_rounded;
  static IconData get check =>
      isIos ? CupertinoIcons.checkmark_alt : Icons.check_rounded;
  static IconData get checkBox =>
      isIos ? CupertinoIcons.checkmark_square_fill : Icons.check_box_rounded;
  static IconData get checkBoxOutlineBlank =>
      isIos ? CupertinoIcons.square : Icons.check_box_outline_blank_rounded;
  static IconData get checkCircle =>
      isIos ? CupertinoIcons.checkmark_circle_fill : Icons.check_circle_rounded;
  static IconData get chevronLeft =>
      isIos ? CupertinoIcons.chevron_left : Icons.chevron_left_rounded;
  static IconData get chevronRight =>
      isIos ? CupertinoIcons.chevron_right : Icons.chevron_right_rounded;
  static IconData get choices => isIos
      ? CupertinoIcons.chevron_up_chevron_down
      : Icons.unfold_more_rounded;
  static IconData get close =>
      isIos ? CupertinoIcons.xmark : Icons.close_rounded;
  static IconData get code => isIos
      ? CupertinoIcons.chevron_left_slash_chevron_right
      : Icons.code_rounded;
  static IconData get contents =>
      isIos ? CupertinoIcons.list_bullet : Icons.toc_rounded;
  static IconData get copy =>
      isIos ? CupertinoIcons.doc_on_doc : Icons.copy_rounded;
  static IconData get darkMode =>
      isIos ? CupertinoIcons.moon : Icons.dark_mode_rounded;
  static IconData get delete =>
      isIos ? CupertinoIcons.trash : Icons.delete_rounded;
  static IconData get edit =>
      isIos ? CupertinoIcons.pencil : Icons.edit_rounded;
  static IconData get editText =>
      isIos ? CupertinoIcons.square_pencil : Icons.edit_note_rounded;
  static IconData get errorOutline => isIos
      ? CupertinoIcons.exclamationmark_circle
      : Icons.error_outline_rounded;
  static IconData get folder =>
      isIos ? CupertinoIcons.folder_fill : Icons.folder_rounded;
  static IconData get folderOpen =>
      isIos ? CupertinoIcons.folder : Icons.folder_open_rounded;
  static IconData get forward10 =>
      isIos ? CupertinoIcons.goforward_10 : Icons.forward_10_rounded;
  static IconData get fullscreen =>
      isIos ? CupertinoIcons.fullscreen : Icons.fullscreen_rounded;
  static IconData get fullscreenExit =>
      isIos ? CupertinoIcons.fullscreen_exit : Icons.fullscreen_exit_rounded;
  static IconData get gridView =>
      isIos ? CupertinoIcons.square_grid_2x2 : Icons.grid_view_rounded;
  static IconData get history =>
      isIos ? CupertinoIcons.clock_fill : Icons.history_rounded;
  static IconData get info => isIos ? CupertinoIcons.info : Icons.info_rounded;
  static IconData get infoOutline =>
      isIos ? CupertinoIcons.info_circle : Icons.info_outline_rounded;
  static IconData get key =>
      isIos ? CupertinoIcons.lock_shield : Icons.key_rounded;
  static IconData get keyboardArrowDown =>
      isIos ? CupertinoIcons.chevron_down : Icons.keyboard_arrow_down_rounded;
  static IconData get keyboardArrowUp =>
      isIos ? CupertinoIcons.chevron_up : Icons.keyboard_arrow_up_rounded;
  static IconData get letters =>
      isIos ? CupertinoIcons.textformat_abc : Icons.abc_rounded;
  static IconData get lightMode =>
      isIos ? CupertinoIcons.sun_max : Icons.light_mode_rounded;
  static IconData get lockOutline =>
      isIos ? CupertinoIcons.lock : Icons.lock_outline_rounded;
  static IconData get marker =>
      isIos ? CupertinoIcons.paintbrush : Icons.border_color_rounded;
  static IconData get move =>
      isIos ? CupertinoIcons.folder : Icons.drive_file_move_rounded;
  static IconData get newFolder => isIos
      ? CupertinoIcons.folder_badge_plus
      : Icons.create_new_folder_rounded;
  static IconData get numbers =>
      isIos ? CupertinoIcons.number : Icons.numbers_rounded;
  static IconData get openInFull => isIos
      ? CupertinoIcons.arrow_up_left_arrow_down_right
      : Icons.open_in_full_rounded;
  static IconData get palette =>
      isIos ? CupertinoIcons.circle_lefthalf_fill : Icons.palette_rounded;
  static IconData get paste =>
      isIos ? CupertinoIcons.doc_on_clipboard : Icons.paste_rounded;
  static IconData get pause =>
      isIos ? CupertinoIcons.pause_fill : Icons.pause_rounded;
  static IconData get person =>
      isIos ? CupertinoIcons.person_fill : Icons.person_rounded;
  static IconData get playArrow =>
      isIos ? CupertinoIcons.play_fill : Icons.play_arrow_rounded;
  static IconData get replace => isIos
      ? CupertinoIcons.arrow_2_circlepath
      : Icons.published_with_changes_rounded;
  static IconData get save =>
      isIos ? CupertinoIcons.square_arrow_down : Icons.save_alt_rounded;
  static IconData get scanText => isIos
      ? CupertinoIcons.doc_text_viewfinder
      : Icons.document_scanner_rounded;
  static IconData get schedule =>
      isIos ? CupertinoIcons.clock : Icons.schedule_rounded;
  static IconData get search =>
      isIos ? CupertinoIcons.search : Icons.search_rounded;
  static IconData get searchOff =>
      isIos ? CupertinoIcons.search : Icons.search_off_rounded;
  static IconData get selectAll =>
      isIos ? CupertinoIcons.checkmark_circle : Icons.select_all_rounded;
  static IconData get settings =>
      isIos ? CupertinoIcons.gear_alt : Icons.settings_rounded;
  static IconData get share =>
      isIos ? CupertinoIcons.share : Icons.share_rounded;
  static IconData get sign =>
      isIos ? CupertinoIcons.signature : Icons.draw_rounded;
  static IconData get sort =>
      isIos ? CupertinoIcons.arrow_up_arrow_down : Icons.sort_rounded;
  static IconData get star =>
      isIos ? CupertinoIcons.star_fill : Icons.star_rounded;
  static IconData get starBorder =>
      isIos ? CupertinoIcons.star : Icons.star_border_rounded;
  static IconData get storage =>
      isIos ? CupertinoIcons.device_phone_portrait : Icons.sd_storage_rounded;
  static IconData get tapFile =>
      isIos ? CupertinoIcons.doc_text : Icons.touch_app_rounded;
  static IconData get textFields =>
      isIos ? CupertinoIcons.textformat : Icons.text_fields_rounded;
  static IconData get translate =>
      isIos ? CupertinoIcons.globe : Icons.translate_rounded;
  static IconData get turn =>
      isIos ? CupertinoIcons.rotate_left : Icons.rotate_90_degrees_ccw_rounded;
  static IconData get unarchive =>
      isIos ? CupertinoIcons.archivebox : Icons.unarchive_rounded;
  static IconData get undo =>
      isIos ? CupertinoIcons.arrow_uturn_left : Icons.undo_rounded;
  static IconData get viewList =>
      isIos ? CupertinoIcons.list_bullet : Icons.view_list_rounded;
  static IconData get web => isIos ? CupertinoIcons.globe : Icons.web_rounded;
  static IconData get wifiOff =>
      isIos ? CupertinoIcons.wifi_slash : Icons.wifi_off_rounded;
}
