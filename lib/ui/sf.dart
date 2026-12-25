// The marks of the app. On Samsung and the web they come from the open Apple-style set
// (cupertino_icons, MIT licence); on iPhone the same names take Apple's own symbols, drawn at
// build time (tool/sym_atlas.swift). A few shapes the set lacks (a mosque) stay as they were.
// Written by tool/gen_sf.py. ignore_for_file: constant_identifier_names
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/material.dart' as m show Icon;
import 'package:flutter/services.dart' show rootBundle;

class Sf {
  Sf._();
  static const String _f = 'CupertinoIcons';
  static const String _p = 'cupertino_icons';

  static const IconData account_balance_outlined = Icons.account_balance_outlined;
  static const IconData account_circle_outlined = IconData(0xf419, fontFamily: _f, fontPackage: _p); // person_crop_circle
  static const IconData account_circle_rounded = IconData(0xf74d, fontFamily: _f, fontPackage: _p); // person_crop_circle_fill
  static const IconData account_tree_outlined = IconData(0xf79c, fontFamily: _f, fontPackage: _p); // rectangle_3_offgrid
  static const IconData add = IconData(0xf489, fontFamily: _f, fontPackage: _p); // add
  static const IconData add_circle_outline = IconData(0xf48a, fontFamily: _f, fontPackage: _p); // add_circled
  static const IconData add_link = IconData(0xf6e5, fontFamily: _f, fontPackage: _p); // link
  static const IconData add_to_home_screen = IconData(0xf776, fontFamily: _f, fontPackage: _p); // plus_app_fill
  static const IconData admin_panel_settings = IconData(0xf6fe, fontFamily: _f, fontPackage: _p); // lock_shield
  static const IconData admin_panel_settings_outlined = IconData(0xf6fe, fontFamily: _f, fontPackage: _p); // lock_shield
  static const IconData agriculture_outlined = Icons.agriculture_outlined;
  static const IconData alt_route = Icons.alt_route;
  static const IconData alternate_email = IconData(0xf574, fontFamily: _f, fontPackage: _p); // at
  static const IconData android = Icons.android;
  static const IconData apple = Icons.apple;
  static const IconData arrow_back = IconData(0xf50a, fontFamily: _f, fontPackage: _p); // arrow_right
  static const IconData arrow_back_ios_new_rounded = IconData(0xf3d2, fontFamily: _f, fontPackage: _p); // chevron_left
  static const IconData arrow_back_rounded = IconData(0xf50a, fontFamily: _f, fontPackage: _p); // arrow_right
  static const IconData arrow_forward = IconData(0xf4fd, fontFamily: _f, fontPackage: _p); // arrow_left
  static const IconData arrow_forward_ios_rounded = IconData(0xf3d3, fontFamily: _f, fontPackage: _p); // chevron_right
  static const IconData article = IconData(0xf639, fontFamily: _f, fontPackage: _p); // doc_text_fill
  static const IconData article_outlined = IconData(0xf638, fontFamily: _f, fontPackage: _p); // doc_text
  static const IconData auto_stories = IconData(0xf3e8, fontFamily: _f, fontPackage: _p); // book_fill
  static const IconData auto_stories_outlined = IconData(0xf3e7, fontFamily: _f, fontPackage: _p); // book
  static const IconData auto_stories_rounded = IconData(0xf3e8, fontFamily: _f, fontPackage: _p); // book_fill
  static const IconData backup_outlined = IconData(0xf8c7, fontFamily: _f, fontPackage: _p); // cloud_upload_fill
  static const IconData badge_outlined = IconData(0xf753, fontFamily: _f, fontPackage: _p); // person_crop_rectangle
  static const IconData balance_outlined = Icons.balance_outlined;
  static const IconData bar_chart = IconData(0xf5c6, fontFamily: _f, fontPackage: _p); // chart_bar_fill
  static const IconData bar_chart_rounded = IconData(0xf5c6, fontFamily: _f, fontPackage: _p); // chart_bar_fill
  static const IconData bedtime = IconData(0xf71d, fontFamily: _f, fontPackage: _p); // moon_zzz_fill
  static const IconData bedtime_outlined = IconData(0xf71c, fontFamily: _f, fontPackage: _p); // moon_zzz
  static const IconData block = IconData(0xf727, fontFamily: _f, fontPackage: _p); // nosign
  static const IconData block_outlined = IconData(0xf727, fontFamily: _f, fontPackage: _p); // nosign
  static const IconData bolt = IconData(0xf598, fontFamily: _f, fontPackage: _p); // bolt_fill
  static const IconData bookmark = IconData(0xf3ea, fontFamily: _f, fontPackage: _p); // bookmark_fill
  static const IconData bookmark_add_outlined = IconData(0xf3e9, fontFamily: _f, fontPackage: _p); // bookmark
  static const IconData bookmark_border = IconData(0xf3e9, fontFamily: _f, fontPackage: _p); // bookmark
  static const IconData bookmark_border_rounded = IconData(0xf3e9, fontFamily: _f, fontPackage: _p); // bookmark
  static const IconData bookmark_outline = IconData(0xf3e9, fontFamily: _f, fontPackage: _p); // bookmark
  static const IconData bookmark_rounded = IconData(0xf3ea, fontFamily: _f, fontPackage: _p); // bookmark_fill
  static const IconData bookmarks_outlined = IconData(0xf3e9, fontFamily: _f, fontPackage: _p); // bookmark
  static const IconData brightness_6_outlined = IconData(0xf5f0, fontFamily: _f, fontPackage: _p); // circle_lefthalf_fill
  static const IconData calculate_outlined = IconData(0xf77d, fontFamily: _f, fontPackage: _p); // plus_slash_minus
  static const IconData calendar_month = IconData(0xf5b0, fontFamily: _f, fontPackage: _p); // calendar
  static const IconData calendar_month_outlined = IconData(0xf5b0, fontFamily: _f, fontPackage: _p); // calendar
  static const IconData camera_alt_outlined = IconData(0xf3f5, fontFamily: _f, fontPackage: _p); // camera
  static const IconData campaign = IconData(0xf7ec, fontFamily: _f, fontPackage: _p); // speaker_2_fill
  static const IconData campaign_outlined = IconData(0xf7eb, fontFamily: _f, fontPackage: _p); // speaker_2
  static const IconData campaign_rounded = IconData(0xf7ec, fontFamily: _f, fontPackage: _p); // speaker_2_fill
  static const IconData cancel = IconData(0xf36e, fontFamily: _f, fontPackage: _p); // xmark_circle_fill
  static const IconData card_giftcard = IconData(0xf689, fontFamily: _f, fontPackage: _p); // gift
  static const IconData card_giftcard_outlined = IconData(0xf689, fontFamily: _f, fontPackage: _p); // gift
  static const IconData category = IconData(0xf805, fontFamily: _f, fontPackage: _p); // square_grid_2x2_fill
  static const IconData celebration_outlined = IconData(0xf68c, fontFamily: _f, fontPackage: _p); // gift_fill
  static const IconData chat = IconData(0xf8c0, fontFamily: _f, fontPackage: _p); // chat_bubble_text_fill
  static const IconData chat_bubble_outline = IconData(0xf3fb, fontFamily: _f, fontPackage: _p); // chat_bubble
  static const IconData check = IconData(0xf8c1, fontFamily: _f, fontPackage: _p); // checkmark_alt
  static const IconData check_box = IconData(0xf5d0, fontFamily: _f, fontPackage: _p); // checkmark_square_fill
  static const IconData check_circle = IconData(0xf3ff, fontFamily: _f, fontPackage: _p); // checkmark_circle_fill
  static const IconData check_circle_outline = IconData(0xf3fe, fontFamily: _f, fontPackage: _p); // checkmark_circle
  static const IconData checkroom_outlined = Icons.checkroom_outlined;
  static const IconData chevron_left = IconData(0xf3d2, fontFamily: _f, fontPackage: _p); // chevron_left
  static const IconData chevron_left_rounded = IconData(0xf3d2, fontFamily: _f, fontPackage: _p); // chevron_left
  static const IconData chevron_right = IconData(0xf3d3, fontFamily: _f, fontPackage: _p); // chevron_right
  static const IconData chevron_right_rounded = IconData(0xf3d3, fontFamily: _f, fontPackage: _p); // chevron_right
  static const IconData child_care_outlined = Icons.child_care_outlined;
  static const IconData chrome_reader_mode_outlined = IconData(0xf3e7, fontFamily: _f, fontPackage: _p); // book
  static const IconData circle = IconData(0xf400, fontFamily: _f, fontPackage: _p); // circle_fill
  static const IconData clean_hands_outlined = Icons.clean_hands_outlined;
  static const IconData close = IconData(0xf404, fontFamily: _f, fontPackage: _p); // xmark
  static const IconData cloud_off_rounded = IconData(0xf5f4, fontFamily: _f, fontPackage: _p); // cloud
  static const IconData code = IconData(0xf5dd, fontFamily: _f, fontPackage: _p); // chevron_left_slash_chevron_right
  static const IconData collections_bookmark_outlined = IconData(0xf3e8, fontFamily: _f, fontPackage: _p); // book_fill
  static const IconData contact_support_outlined = IconData(0xf78f, fontFamily: _f, fontPackage: _p); // question_circle
  static const IconData content_paste = IconData(0xf632, fontFamily: _f, fontPackage: _p); // doc_on_clipboard
  static const IconData copy = IconData(0xf634, fontFamily: _f, fontPackage: _p); // doc_on_doc
  static const IconData copy_rounded = IconData(0xf634, fontFamily: _f, fontPackage: _p); // doc_on_doc
  static const IconData create_new_folder_outlined = IconData(0xf678, fontFamily: _f, fontPackage: _p); // folder_badge_plus
  static const IconData dark_mode_outlined = IconData(0xf719, fontFamily: _f, fontPackage: _p); // moon_fill
  static const IconData dashboard_customize = IconData(0xf804, fontFamily: _f, fontPackage: _p); // square_grid_2x2
  static const IconData data_usage = IconData(0xf5c8, fontFamily: _f, fontPackage: _p); // chart_pie_fill
  static const IconData date_range = IconData(0xf5b0, fontFamily: _f, fontPackage: _p); // calendar
  static const IconData date_range_outlined = IconData(0xf5b0, fontFamily: _f, fontPackage: _p); // calendar
  static const IconData delete_forever_outlined = IconData(0xf4c4, fontFamily: _f, fontPackage: _p); // trash
  static const IconData delete_outline = IconData(0xf4c4, fontFamily: _f, fontPackage: _p); // trash
  static const IconData delete_sweep_outlined = IconData(0xf4c4, fontFamily: _f, fontPackage: _p); // trash
  static const IconData diamond_outlined = Icons.diamond_outlined;
  static const IconData directions_car_outlined = IconData(0xf36f, fontFamily: _f, fontPackage: _p); // car_fill
  static const IconData done_all = IconData(0xf8c3, fontFamily: _f, fontPackage: _p); // checkmark_alt_circle_fill
  static const IconData download = IconData(0xf4fb, fontFamily: _f, fontPackage: _p); // arrow_down_to_line
  static const IconData download_done = IconData(0xf4ec, fontFamily: _f, fontPackage: _p); // arrow_down_circle_fill
  static const IconData download_for_offline_outlined = IconData(0xf4eb, fontFamily: _f, fontPackage: _p); // arrow_down_circle
  static const IconData download_outlined = IconData(0xf4fb, fontFamily: _f, fontPackage: _p); // arrow_down_to_line
  static const IconData download_rounded = IconData(0xf4fb, fontFamily: _f, fontPackage: _p); // arrow_down_to_line
  static const IconData drafts_outlined = IconData(0xf64d, fontFamily: _f, fontPackage: _p); // envelope_open
  static const IconData drag_handle = IconData(0xf6e1, fontFamily: _f, fontPackage: _p); // line_horizontal_3
  static const IconData eco_outlined = Icons.eco_outlined;
  static const IconData edit = IconData(0xf37e, fontFamily: _f, fontPackage: _p); // pencil
  static const IconData edit_calendar = IconData(0xf5b2, fontFamily: _f, fontPackage: _p); // calendar_badge_plus
  static const IconData edit_note = IconData(0xf417, fontFamily: _f, fontPackage: _p); // square_pencil
  static const IconData edit_note_outlined = IconData(0xf417, fontFamily: _f, fontPackage: _p); // square_pencil
  static const IconData edit_note_rounded = IconData(0xf417, fontFamily: _f, fontPackage: _p); // square_pencil
  static const IconData edit_outlined = IconData(0xf37e, fontFamily: _f, fontPackage: _p); // pencil
  static const IconData elderly_outlined = Icons.elderly_outlined;
  static const IconData email_outlined = IconData(0xf422, fontFamily: _f, fontPackage: _p); // envelope
  static const IconData emoji_events = Icons.emoji_events;
  static const IconData emoji_events_outlined = Icons.emoji_events_outlined;
  static const IconData emoji_symbols_outlined = Icons.emoji_symbols_outlined;
  static const IconData error_outline = IconData(0xf658, fontFamily: _f, fontPackage: _p); // exclamationmark_circle
  static const IconData event = IconData(0xf5b0, fontFamily: _f, fontPackage: _p); // calendar
  static const IconData event_available = IconData(0xf5b2, fontFamily: _f, fontPackage: _p); // calendar_badge_plus
  static const IconData event_available_outlined = IconData(0xf5b2, fontFamily: _f, fontPackage: _p); // calendar_badge_plus
  static const IconData event_busy = IconData(0xf5b1, fontFamily: _f, fontPackage: _p); // calendar_badge_minus
  static const IconData event_note = IconData(0xf8b6, fontFamily: _f, fontPackage: _p); // calendar_today
  static const IconData event_note_outlined = IconData(0xf8b6, fontFamily: _f, fontPackage: _p); // calendar_today
  static const IconData event_outlined = IconData(0xf5b0, fontFamily: _f, fontPackage: _p); // calendar
  static const IconData expand_less = IconData(0xf5e5, fontFamily: _f, fontPackage: _p); // chevron_up
  static const IconData expand_more = IconData(0xf5d5, fontFamily: _f, fontPackage: _p); // chevron_down
  static const IconData explore_outlined = IconData(0xf8ca, fontFamily: _f, fontPackage: _p); // compass
  static const IconData facebook = Icons.facebook;
  static const IconData fact_check_outlined = IconData(0xf5c9, fontFamily: _f, fontPackage: _p); // checkmark_rectangle
  static const IconData family_restroom = IconData(0xf741, fontFamily: _f, fontPackage: _p); // person_2_fill
  static const IconData favorite = IconData(0xf443, fontFamily: _f, fontPackage: _p); // heart_fill
  static const IconData favorite_border = IconData(0xf442, fontFamily: _f, fontPackage: _p); // heart
  static const IconData flag = IconData(0xf66f, fontFamily: _f, fontPackage: _p); // flag_fill
  static const IconData flag_outlined = IconData(0xf42c, fontFamily: _f, fontPackage: _p); // flag
  static const IconData flight_takeoff = IconData(0xf4d4, fontFamily: _f, fontPackage: _p); // airplane
  static const IconData folder = IconData(0xf434, fontFamily: _f, fontPackage: _p); // folder
  static const IconData folder_copy_outlined = IconData(0xf434, fontFamily: _f, fontPackage: _p); // folder
  static const IconData folder_open = IconData(0xf435, fontFamily: _f, fontPackage: _p); // folder_fill
  static const IconData folder_outlined = IconData(0xf434, fontFamily: _f, fontPackage: _p); // folder
  static const IconData font_download_outlined = IconData(0xf85c, fontFamily: _f, fontPackage: _p); // textformat
  static const IconData format_list_bulleted_rounded = IconData(0xf6e8, fontFamily: _f, fontPackage: _p, matchTextDirection: true); // list_bullet
  static const IconData format_quote = IconData(0xf796, fontFamily: _f, fontPackage: _p); // quote_bubble_fill
  static const IconData format_quote_rounded = IconData(0xf796, fontFamily: _f, fontPackage: _p); // quote_bubble_fill
  static const IconData format_size = IconData(0xf861, fontFamily: _f, fontPackage: _p); // textformat_size
  static const IconData forum = IconData(0xf8bd, fontFamily: _f, fontPackage: _p); // chat_bubble_2_fill
  static const IconData forum_outlined = IconData(0xf8bc, fontFamily: _f, fontPackage: _p); // chat_bubble_2
  static const IconData forum_rounded = IconData(0xf8bd, fontFamily: _f, fontPackage: _p); // chat_bubble_2_fill
  static const IconData forward_10 = IconData(0xf698, fontFamily: _f, fontPackage: _p); // goforward_10
  static const IconData front_hand_outlined = IconData(0xf6b1, fontFamily: _f, fontPackage: _p); // hand_raised
  static const IconData fullscreen = IconData(0xf386, fontFamily: _f, fontPackage: _p); // fullscreen
  static const IconData fullscreen_exit = IconData(0xf37d, fontFamily: _f, fontPackage: _p); // fullscreen_exit
  static const IconData gavel_outlined = IconData(0xf6aa, fontFamily: _f, fontPackage: _p); // hammer_fill
  static const IconData graphic_eq = IconData(0xf894, fontFamily: _f, fontPackage: _p); // waveform
  static const IconData graphic_eq_rounded = IconData(0xf894, fontFamily: _f, fontPackage: _p); // waveform
  static const IconData grid_view_outlined = IconData(0xf804, fontFamily: _f, fontPackage: _p); // square_grid_2x2
  static const IconData grid_view_rounded = IconData(0xf805, fontFamily: _f, fontPackage: _p); // square_grid_2x2_fill
  static const IconData group = IconData(0xf741, fontFamily: _f, fontPackage: _p); // person_2_fill
  static const IconData group_add_outlined = IconData(0xf741, fontFamily: _f, fontPackage: _p); // person_2_fill
  static const IconData group_outlined = IconData(0xf740, fontFamily: _f, fontPackage: _p); // person_2
  static const IconData groups = IconData(0xf47c, fontFamily: _f, fontPackage: _p); // person_3_fill
  static const IconData groups_outlined = IconData(0xf47b, fontFamily: _f, fontPackage: _p); // person_3
  static const IconData groups_rounded = IconData(0xf47c, fontFamily: _f, fontPackage: _p); // person_3_fill
  static const IconData handshake_outlined = Icons.handshake_outlined;
  static const IconData headphones = IconData(0xf6bb, fontFamily: _f, fontPackage: _p); // headphones
  static const IconData headphones_outlined = IconData(0xf6bb, fontFamily: _f, fontPackage: _p); // headphones
  static const IconData headphones_rounded = IconData(0xf6bb, fontFamily: _f, fontPackage: _p); // headphones
  static const IconData headset = IconData(0xf6bb, fontFamily: _f, fontPackage: _p); // headphones
  static const IconData headset_mic = IconData(0xf6bb, fontFamily: _f, fontPackage: _p); // headphones
  static const IconData healing_outlined = IconData(0xf584, fontFamily: _f, fontPackage: _p); // bandage
  static const IconData hearing_outlined = IconData(0xf642, fontFamily: _f, fontPackage: _p); // ear
  static const IconData help_outline = IconData(0xf78f, fontFamily: _f, fontPackage: _p); // question_circle
  static const IconData history = IconData(0xf4be, fontFamily: _f, fontPackage: _p); // clock
  static const IconData home_outlined = IconData(0xf447, fontFamily: _f, fontPackage: _p); // house
  static const IconData home_rounded = IconData(0xf6ca, fontFamily: _f, fontPackage: _p); // house_fill
  static const IconData hourglass_empty = IconData(0xf6c7, fontFamily: _f, fontPackage: _p); // hourglass
  static const IconData hourglass_top = IconData(0xf6c7, fontFamily: _f, fontPackage: _p); // hourglass
  static const IconData image_outlined = IconData(0xf767, fontFamily: _f, fontPackage: _p); // photo
  static const IconData inbox_outlined = IconData(0xf871, fontFamily: _f, fontPackage: _p); // tray
  static const IconData info_outline = IconData(0xf44c, fontFamily: _f, fontPackage: _p); // info_circle
  static const IconData info_outline_rounded = IconData(0xf44c, fontFamily: _f, fontPackage: _p); // info_circle
  static const IconData insert_drive_file_outlined = IconData(0xf62d, fontFamily: _f, fontPackage: _p); // doc
  static const IconData insights = IconData(0xf8e2, fontFamily: _f, fontPackage: _p); // graph_square_fill
  static const IconData inventory_2_outlined = IconData(0xf4e1, fontFamily: _f, fontPackage: _p); // archivebox
  static const IconData keyboard_arrow_down = IconData(0xf5d5, fontFamily: _f, fontPackage: _p); // chevron_down
  static const IconData keyboard_arrow_up = IconData(0xf5e5, fontFamily: _f, fontPackage: _p); // chevron_up
  static const IconData label_outline = IconData(0xf48c, fontFamily: _f, fontPackage: _p); // tag
  static const IconData landscape_outlined = Icons.landscape_outlined;
  static const IconData language = IconData(0xf68d, fontFamily: _f, fontPackage: _p); // globe
  static const IconData leaderboard_outlined = IconData(0xf5c5, fontFamily: _f, fontPackage: _p); // chart_bar
  static const IconData library_books = IconData(0xf81d, fontFamily: _f, fontPackage: _p); // square_stack_fill
  static const IconData library_books_outlined = IconData(0xf81d, fontFamily: _f, fontPackage: _p); // square_stack_fill
  static const IconData library_music_outlined = IconData(0xf6bb, fontFamily: _f, fontPackage: _p); // headphones
  static const IconData light_mode_outlined = IconData(0xf4b6, fontFamily: _f, fontPackage: _p); // sun_max
  static const IconData lightbulb = IconData(0xf6de, fontFamily: _f, fontPackage: _p); // lightbulb_fill
  static const IconData lightbulb_outline = IconData(0xf6dd, fontFamily: _f, fontPackage: _p); // lightbulb
  static const IconData lightbulb_outline_rounded = IconData(0xf6dd, fontFamily: _f, fontPackage: _p); // lightbulb
  static const IconData link = IconData(0xf6e5, fontFamily: _f, fontPackage: _p); // link
  static const IconData list_alt = IconData(0xf6ea, fontFamily: _f, fontPackage: _p, matchTextDirection: true); // list_bullet_indent
  static const IconData list_rounded = IconData(0xf6e8, fontFamily: _f, fontPackage: _p, matchTextDirection: true); // list_bullet
  static const IconData live_tv = IconData(0xf884, fontFamily: _f, fontPackage: _p); // tv_fill
  static const IconData local_drink_outlined = Icons.local_drink_outlined;
  static const IconData local_fire_department = IconData(0xf673, fontFamily: _f, fontPackage: _p); // flame_fill
  static const IconData local_fire_department_outlined = IconData(0xf672, fontFamily: _f, fontPackage: _p); // flame
  static const IconData local_library_outlined = IconData(0xf3e8, fontFamily: _f, fontPackage: _p); // book_fill
  static const IconData local_library_rounded = IconData(0xf3e8, fontFamily: _f, fontPackage: _p); // book_fill
  static const IconData location_city = IconData(0xf8b5, fontFamily: _f, fontPackage: _p); // building_2_fill
  static const IconData lock_outline = IconData(0xf4c8, fontFamily: _f, fontPackage: _p); // lock
  static const IconData login = IconData(0xf90e, fontFamily: _f, fontPackage: _p); // square_arrow_right
  static const IconData logout = IconData(0xf90e, fontFamily: _f, fontPackage: _p); // square_arrow_right
  static const IconData mail_outline = IconData(0xf422, fontFamily: _f, fontPackage: _p); // mail
  static const IconData man_outlined = Icons.man_outlined;
  static const IconData manage_accounts = IconData(0xf74d, fontFamily: _f, fontPackage: _p); // person_crop_circle_fill
  static const IconData manage_accounts_outlined = IconData(0xf419, fontFamily: _f, fontPackage: _p); // person_crop_circle
  static const IconData manage_search = IconData(0xf4a5, fontFamily: _f, fontPackage: _p); // search
  static const IconData medical_services_outlined = IconData(0xf584, fontFamily: _f, fontPackage: _p); // bandage
  static const IconData menu = IconData(0xf6e1, fontFamily: _f, fontPackage: _p); // line_horizontal_3
  static const IconData menu_book = IconData(0xf3e8, fontFamily: _f, fontPackage: _p); // book_fill
  static const IconData menu_book_outlined = IconData(0xf3e7, fontFamily: _f, fontPackage: _p); // book
  static const IconData menu_book_rounded = IconData(0xf3e8, fontFamily: _f, fontPackage: _p); // book_fill
  static const IconData menu_rounded = IconData(0xf6e1, fontFamily: _f, fontPackage: _p); // line_horizontal_3
  static const IconData mic = IconData(0xf461, fontFamily: _f, fontPackage: _p); // mic_fill
  static const IconData mic_none = IconData(0xf460, fontFamily: _f, fontPackage: _p); // mic
  static const IconData mic_none_outlined = IconData(0xf460, fontFamily: _f, fontPackage: _p); // mic
  static const IconData mic_rounded = IconData(0xf461, fontFamily: _f, fontPackage: _p); // mic_fill
  static const IconData military_tech = IconData(0xf7c4, fontFamily: _f, fontPackage: _p); // rosette
  static const IconData military_tech_outlined = IconData(0xf7c4, fontFamily: _f, fontPackage: _p); // rosette
  static const IconData more_horiz_rounded = IconData(0xf46a, fontFamily: _f, fontPackage: _p); // ellipsis
  static const IconData more_vert = IconData(0xf8da, fontFamily: _f, fontPackage: _p); // ellipsis_vertical
  static const IconData mosque = Icons.mosque;
  static const IconData mosque_outlined = Icons.mosque_outlined;
  static const IconData mosque_rounded = Icons.mosque_rounded;
  static const IconData music_note_outlined = IconData(0xf894, fontFamily: _f, fontPackage: _p); // waveform
  static const IconData my_location = IconData(0xf6ef, fontFamily: _f, fontPackage: _p); // location_circle
  static const IconData new_releases_outlined = IconData(0xf5ae, fontFamily: _f, fontPackage: _p); // burst
  static const IconData nightlight_outlined = IconData(0xf716, fontFamily: _f, fontPackage: _p); // moon
  static const IconData nightlight_round = IconData(0xf719, fontFamily: _f, fontPackage: _p); // moon_fill
  static const IconData nights_stay_outlined = IconData(0xf71a, fontFamily: _f, fontPackage: _p); // moon_stars
  static const IconData north_west = Icons.north_west;
  static const IconData notifications_active = IconData(0xf3e2, fontFamily: _f, fontPackage: _p); // bell_fill
  static const IconData notifications_active_outlined = IconData(0xf3e2, fontFamily: _f, fontPackage: _p); // bell_fill
  static const IconData notifications_none = IconData(0xf3e1, fontFamily: _f, fontPackage: _p); // bell
  static const IconData notifications_paused_outlined = IconData(0xf58c, fontFamily: _f, fontPackage: _p); // bell_slash
  static const IconData open_in_new = IconData(0xf53a, fontFamily: _f, fontPackage: _p); // arrow_up_right_square_fill
  static const IconData open_in_new_rounded = IconData(0xf53a, fontFamily: _f, fontPackage: _p); // arrow_up_right_square_fill
  static const IconData paid_outlined = IconData(0xf8ea, fontFamily: _f, fontPackage: _p); // money_dollar_circle
  static const IconData palette_outlined = IconData(0xf72e, fontFamily: _f, fontPackage: _p); // paintbrush
  static const IconData park_outlined = Icons.park_outlined;
  static const IconData pause = IconData(0xf478, fontFamily: _f, fontPackage: _p); // pause_fill
  static const IconData pause_circle_outline = IconData(0xf736, fontFamily: _f, fontPackage: _p); // pause_circle
  static const IconData pending_actions_outlined = IconData(0xf4be, fontFamily: _f, fontPackage: _p); // clock
  static const IconData people_outline = IconData(0xf740, fontFamily: _f, fontPackage: _p); // person_2
  static const IconData person = IconData(0xf47e, fontFamily: _f, fontPackage: _p); // person_fill
  static const IconData person_add = IconData(0xf480, fontFamily: _f, fontPackage: _p); // person_add_solid
  static const IconData person_add_alt = IconData(0xf480, fontFamily: _f, fontPackage: _p); // person_badge_plus_fill
  static const IconData person_add_alt_1 = IconData(0xf480, fontFamily: _f, fontPackage: _p); // person_badge_plus_fill
  static const IconData person_off_outlined = IconData(0xf74c, fontFamily: _f, fontPackage: _p); // person_crop_circle_badge_xmark
  static const IconData person_outline = IconData(0xf47d, fontFamily: _f, fontPackage: _p); // person
  static const IconData person_pin = IconData(0xf756, fontFamily: _f, fontPackage: _p); // person_crop_square_fill
  static const IconData person_search = IconData(0xf419, fontFamily: _f, fontPackage: _p); // person_crop_circle
  static const IconData pets_outlined = Icons.pets_outlined;
  static const IconData phone_android = IconData(0xf8cf, fontFamily: _f, fontPackage: _p); // device_phone_portrait
  static const IconData phone_android_outlined = IconData(0xf8cf, fontFamily: _f, fontPackage: _p); // device_phone_portrait
  static const IconData photo_camera_front_outlined = IconData(0xf3f5, fontFamily: _f, fontPackage: _p); // camera
  static const IconData place_outlined = IconData(0xf455, fontFamily: _f, fontPackage: _p); // placemark
  static const IconData play_arrow = IconData(0xf488, fontFamily: _f, fontPackage: _p); // play_fill
  static const IconData play_arrow_rounded = IconData(0xf488, fontFamily: _f, fontPackage: _p); // play_fill
  static const IconData play_circle_fill = IconData(0xf770, fontFamily: _f, fontPackage: _p); // play_circle_fill
  static const IconData play_circle_fill_rounded = IconData(0xf770, fontFamily: _f, fontPackage: _p); // play_circle_fill
  static const IconData play_circle_outline = IconData(0xf76f, fontFamily: _f, fontPackage: _p); // play_circle
  static const IconData play_circle_outline_rounded = IconData(0xf76f, fontFamily: _f, fontPackage: _p); // play_circle
  static const IconData playlist_add = IconData(0xf850, fontFamily: _f, fontPackage: _p, matchTextDirection: true); // text_badge_plus
  static const IconData playlist_add_check = IconData(0xf84e, fontFamily: _f, fontPackage: _p); // text_badge_checkmark
  static const IconData playlist_play = IconData(0xf6e8, fontFamily: _f, fontPackage: _p, matchTextDirection: true); // list_bullet
  static const IconData privacy_tip_outlined = IconData(0xf7cf, fontFamily: _f, fontPackage: _p); // shield
  static const IconData psychology = Icons.psychology;
  static const IconData psychology_outlined = Icons.psychology_outlined;
  static const IconData public_outlined = IconData(0xf68d, fontFamily: _f, fontPackage: _p); // globe
  static const IconData publish = IconData(0xf527, fontFamily: _f, fontPackage: _p); // arrow_up_circle_fill
  static const IconData push_pin = IconData(0xf76c, fontFamily: _f, fontPackage: _p); // pin_fill
  static const IconData push_pin_outlined = IconData(0xf76b, fontFamily: _f, fontPackage: _p); // pin
  static const IconData qr_code_2 = IconData(0xf78c, fontFamily: _f, fontPackage: _p); // qrcode
  static const IconData question_answer_outlined = IconData(0xf8bc, fontFamily: _f, fontPackage: _p); // chat_bubble_2
  static const IconData quiz = IconData(0xf790, fontFamily: _f, fontPackage: _p); // question_circle_fill
  static const IconData quiz_outlined = IconData(0xf790, fontFamily: _f, fontPackage: _p); // question_circle_fill
  static const IconData radio_button_checked = IconData(0xf7e1, fontFamily: _f, fontPackage: _p); // smallcircle_fill_circle
  static const IconData radio_button_off = IconData(0xf401, fontFamily: _f, fontPackage: _p); // circle
  static const IconData radio_button_unchecked = IconData(0xf401, fontFamily: _f, fontPackage: _p); // circle
  static const IconData receipt_long_outlined = IconData(0xf636, fontFamily: _f, fontPackage: _p); // doc_plaintext
  static const IconData recommend_outlined = IconData(0xf6b7, fontFamily: _f, fontPackage: _p); // hand_thumbsup
  static const IconData record_voice_over_outlined = IconData(0xf895, fontFamily: _f, fontPackage: _p); // waveform_circle
  static const IconData refresh = IconData(0xf49a, fontFamily: _f, fontPackage: _p); // arrow_clockwise
  static const IconData remove = IconData(0xf70f, fontFamily: _f, fontPackage: _p); // minus
  static const IconData remove_circle_outline = IconData(0xf463, fontFamily: _f, fontPackage: _p); // minus_circle
  static const IconData replay = IconData(0xf21c, fontFamily: _f, fontPackage: _p); // arrow_counterclockwise
  static const IconData replay_10 = IconData(0xf68f, fontFamily: _f, fontPackage: _p); // gobackward_10
  static const IconData replay_outlined = IconData(0xf21c, fontFamily: _f, fontPackage: _p); // arrow_counterclockwise
  static const IconData reply = IconData(0xf4c6, fontFamily: _f, fontPackage: _p); // reply
  static const IconData restaurant_outlined = Icons.restaurant_outlined;
  static const IconData restore = IconData(0xf21c, fontFamily: _f, fontPackage: _p); // arrow_counterclockwise
  static const IconData route_outlined = Icons.route_outlined;
  static const IconData rule_folder_outlined = IconData(0xf677, fontFamily: _f, fontPackage: _p); // folder_badge_person_crop
  static const IconData save = IconData(0xf875, fontFamily: _f, fontPackage: _p); // tray_arrow_down_fill
  static const IconData save_outlined = IconData(0xf874, fontFamily: _f, fontPackage: _p); // tray_arrow_down
  static const IconData savings_outlined = Icons.savings_outlined;
  static const IconData schedule = IconData(0xf4be, fontFamily: _f, fontPackage: _p); // clock
  static const IconData schedule_outlined = IconData(0xf4be, fontFamily: _f, fontPackage: _p); // clock
  static const IconData school_outlined = Icons.school_outlined;
  static const IconData school_rounded = Icons.school_rounded;
  static const IconData sd_storage_outlined = IconData(0xf4e1, fontFamily: _f, fontPackage: _p); // archivebox
  static const IconData search = IconData(0xf4a5, fontFamily: _f, fontPackage: _p); // search
  static const IconData search_off = IconData(0xf4a5, fontFamily: _f, fontPackage: _p); // search
  static const IconData search_off_rounded = IconData(0xf4a5, fontFamily: _f, fontPackage: _p); // search
  static const IconData search_rounded = IconData(0xf4a5, fontFamily: _f, fontPackage: _p); // search
  static const IconData security_outlined = IconData(0xf7cf, fontFamily: _f, fontPackage: _p); // shield
  static const IconData self_improvement = Icons.self_improvement;
  static const IconData send = IconData(0xf734, fontFamily: _f, fontPackage: _p); // paperplane_fill
  static const IconData send_outlined = IconData(0xf733, fontFamily: _f, fontPackage: _p); // paperplane
  static const IconData send_rounded = IconData(0xf734, fontFamily: _f, fontPackage: _p); // paperplane_fill
  static const IconData sensors = IconData(0xf63c, fontFamily: _f, fontPackage: _p); // dot_radiowaves_left_right
  static const IconData settings = IconData(0xf43d, fontFamily: _f, fontPackage: _p); // gear_alt_fill
  static const IconData settings_rounded = IconData(0xf43d, fontFamily: _f, fontPackage: _p); // gear_alt_fill
  static const IconData share = IconData(0xf4ca, fontFamily: _f, fontPackage: _p); // share
  static const IconData share_outlined = IconData(0xf4ca, fontFamily: _f, fontPackage: _p); // share
  static const IconData share_rounded = IconData(0xf4ca, fontFamily: _f, fontPackage: _p); // share
  static const IconData shield_outlined = IconData(0xf7cf, fontFamily: _f, fontPackage: _p); // shield
  static const IconData shop = IconData(0xf57e, fontFamily: _f, fontPackage: _p); // bag
  static const IconData short_text = IconData(0xf84c, fontFamily: _f, fontPackage: _p); // text_alignright
  static const IconData skip_next = IconData(0xf682, fontFamily: _f, fontPackage: _p); // forward_end_fill
  static const IconData skip_previous = IconData(0xf57b, fontFamily: _f, fontPackage: _p); // backward_end_fill
  static const IconData smart_display = IconData(0xf772, fontFamily: _f, fontPackage: _p); // play_rectangle_fill
  static const IconData smart_display_outlined = IconData(0xf771, fontFamily: _f, fontPackage: _p); // play_rectangle
  static const IconData smart_toy_outlined = IconData(0xf6dd, fontFamily: _f, fontPackage: _p); // lightbulb
  static const IconData sort = IconData(0xf51f, fontFamily: _f, fontPackage: _p); // arrow_up_arrow_down
  static const IconData south = Icons.south;
  static const IconData spa_outlined = Icons.spa_outlined;
  static const IconData speed = IconData(0xf7f5, fontFamily: _f, fontPackage: _p); // speedometer
  static const IconData star = IconData(0xf822, fontFamily: _f, fontPackage: _p); // star_fill
  static const IconData star_border = IconData(0xf81f, fontFamily: _f, fontPackage: _p); // star
  static const IconData star_outline_rounded = IconData(0xf81f, fontFamily: _f, fontPackage: _p); // star
  static const IconData star_rounded = IconData(0xf822, fontFamily: _f, fontPackage: _p); // star_fill
  static const IconData stars = IconData(0xf821, fontFamily: _f, fontPackage: _p); // star_circle_fill
  static const IconData sticky_note_2_outlined = IconData(0xf417, fontFamily: _f, fontPackage: _p); // square_pencil
  static const IconData stop = IconData(0xf82b, fontFamily: _f, fontPackage: _p); // stop_fill
  static const IconData stop_circle_outlined = IconData(0xf82a, fontFamily: _f, fontPackage: _p); // stop_circle_fill
  static const IconData storefront_outlined = Icons.storefront_outlined;
  static const IconData subdirectory_arrow_left = Icons.subdirectory_arrow_left;
  static const IconData sunny_snowing = IconData(0xf83b, fontFamily: _f, fontPackage: _p); // sun_haze_fill
  static const IconData swap_vert = IconData(0xf51f, fontFamily: _f, fontPackage: _p); // arrow_up_arrow_down
  static const IconData system_update = IconData(0xf4fc, fontFamily: _f, fontPackage: _p); // arrow_down_to_line_alt
  static const IconData tag = IconData(0xf728, fontFamily: _f, fontPackage: _p); // number
  static const IconData task_alt = IconData(0xf3fe, fontFamily: _f, fontPackage: _p); // checkmark_circle
  static const IconData terrain_outlined = Icons.terrain_outlined;
  static const IconData text_decrease = IconData(0xf861, fontFamily: _f, fontPackage: _p); // textformat_size
  static const IconData text_fields = IconData(0xf85c, fontFamily: _f, fontPackage: _p); // textformat
  static const IconData text_increase = IconData(0xf861, fontFamily: _f, fontPackage: _p); // textformat_size
  static const IconData thumb_down = IconData(0xf6b6, fontFamily: _f, fontPackage: _p); // hand_thumbsdown_fill
  static const IconData thumb_down_alt_outlined = IconData(0xf6b5, fontFamily: _f, fontPackage: _p); // hand_thumbsdown
  static const IconData thumb_up = IconData(0xf6b8, fontFamily: _f, fontPackage: _p); // hand_thumbsup_fill
  static const IconData thumb_up_alt_outlined = IconData(0xf6b7, fontFamily: _f, fontPackage: _p); // hand_thumbsup
  static const IconData timer_outlined = IconData(0xf868, fontFamily: _f, fontPackage: _p); // timer
  static const IconData today = IconData(0xf8b6, fontFamily: _f, fontPackage: _p); // calendar_today
  static const IconData touch_app_outlined = IconData(0xf6b0, fontFamily: _f, fontPackage: _p); // hand_point_right_fill
  static const IconData travel_explore_outlined = IconData(0xf68d, fontFamily: _f, fontPackage: _p); // globe
  static const IconData trending_up = IconData(0xf8e2, fontFamily: _f, fontPackage: _p); // graph_square_fill
  static const IconData tune = IconData(0xf7dc, fontFamily: _f, fontPackage: _p); // slider_horizontal_3
  static const IconData tune_rounded = IconData(0xf7dc, fontFamily: _f, fontPackage: _p); // slider_horizontal_3
  static const IconData undo = IconData(0xf544, fontFamily: _f, fontPackage: _p); // arrow_uturn_left
  static const IconData upload = IconData(0xf53d, fontFamily: _f, fontPackage: _p); // arrow_up_to_line
  static const IconData verified = IconData(0xf5cc, fontFamily: _f, fontPackage: _p); // checkmark_seal_fill
  static const IconData verified_outlined = IconData(0xf5cb, fontFamily: _f, fontPackage: _p); // checkmark_seal
  static const IconData verified_user = IconData(0xf5ce, fontFamily: _f, fontPackage: _p); // checkmark_shield_fill
  static const IconData visibility = IconData(0xf425, fontFamily: _f, fontPackage: _p); // eye_fill
  static const IconData visibility_off_outlined = IconData(0xf662, fontFamily: _f, fontPackage: _p); // eye_slash
  static const IconData visibility_outlined = IconData(0xf424, fontFamily: _f, fontPackage: _p); // eye
  static const IconData volume_up = IconData(0xf3ba, fontFamily: _f, fontPackage: _p); // speaker_3_fill
  static const IconData volunteer_activism_outlined = IconData(0xf443, fontFamily: _f, fontPackage: _p); // heart_fill
  static const IconData warning_amber_outlined = IconData(0xf660, fontFamily: _f, fontPackage: _p); // exclamationmark_triangle
  static const IconData watch_later = IconData(0xf403, fontFamily: _f, fontPackage: _p); // clock_fill
  static const IconData watch_later_outlined = IconData(0xf4be, fontFamily: _f, fontPackage: _p); // clock
  static const IconData water_drop_outlined = IconData(0xf8d8, fontFamily: _f, fontPackage: _p); // drop
  static const IconData wb_sunny_outlined = IconData(0xf4b6, fontFamily: _f, fontPackage: _p); // sun_max
  static const IconData wb_twilight = IconData(0xf841, fontFamily: _f, fontPackage: _p); // sunset_fill
  static const IconData widgets_outlined = IconData(0xf804, fontFamily: _f, fontPackage: _p); // square_grid_2x2
  static const IconData wifi_off = IconData(0xf89d, fontFamily: _f, fontPackage: _p); // wifi_slash
  static const IconData wifi_off_rounded = IconData(0xf89d, fontFamily: _f, fontPackage: _p); // wifi_slash
  static const IconData woman_outlined = Icons.woman_outlined;
  static const IconData work_outline = IconData(0xf5a1, fontFamily: _f, fontPackage: _p); // briefcase
  static const IconData workspace_premium = IconData(0xf7c4, fontFamily: _f, fontPackage: _p); // rosette
  static const IconData workspace_premium_outlined = IconData(0xf7c4, fontFamily: _f, fontPackage: _p); // rosette
}

/// The real Apple symbols, drawn at build time for the iPhone (tool/sym_atlas.swift) and kept by the
/// code of the open glyph they stand for. On Samsung the file is absent and the open glyphs stay.
class SymAtlas {
  SymAtlas._();
  static final Map<int, (ui.Image, double, double)> _img = {};
  static bool get on => _img.isNotEmpty;

  static Future<void> load() async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.macOS)) return;
    ByteData d;
    try {
      d = await rootBundle.load('assets/sym/sym.bin');
    } catch (_) {
      return;
    }
    if (d.lengthInBytes < 6 || String.fromCharCodes(d.buffer.asUint8List(d.offsetInBytes, 4)) != 'SYM1') return;
    final n = d.getUint16(4, Endian.little);
    var p = 6;
    final jobs = <Future<void>>[];
    for (var i = 0; i < n && p + 16 <= d.lengthInBytes; i++) {
      final cp = d.getUint32(p, Endian.little);
      final w = d.getFloat32(p + 4, Endian.little), h = d.getFloat32(p + 8, Endian.little);
      final len = d.getUint32(p + 12, Endian.little);
      p += 16;
      if (p + len > d.lengthInBytes) break;
      final bytes = Uint8List.sublistView(d, p, p + len);
      p += len;
      jobs.add(() async {
        try {
          final codec = await ui.instantiateImageCodec(bytes);
          final f = await codec.getNextFrame();
          _img[cp] = (f.image, w / 100, h / 100);
        } catch (_) {}
      }());
    }
    await Future.wait(jobs);
  }

  static (ui.Image, double, double)? of(IconData i) {
    if (_img.isEmpty) return null;
    if (i.fontFamily == 'CupertinoIcons') return _img[i.codePoint];
    if (i.fontFamily == 'MaterialIcons') return _img[i.codePoint | 0x80000000];
    return null;
  }
}

/// The app's icon: the real Apple symbol on iPhone where there is one, the glyph everywhere else.
/// It takes the place of Flutter's own Icon in every page, with the same settings.
class Icon extends StatelessWidget {
  final IconData? icon;
  final double? size, fill, weight, grade, opticalSize;
  final Color? color;
  final List<Shadow>? shadows;
  final String? semanticLabel;
  final TextDirection? textDirection;
  final bool? applyTextScaling;
  final BlendMode? blendMode;
  final FontWeight? fontWeight;
  const Icon(this.icon,
      {super.key,
      this.size,
      this.fill,
      this.weight,
      this.grade,
      this.opticalSize,
      this.color,
      this.shadows,
      this.semanticLabel,
      this.textDirection,
      this.applyTextScaling,
      this.blendMode,
      this.fontWeight});

  @override
  Widget build(BuildContext context) {
    final i = icon;
    final sym = i == null ? null : SymAtlas.of(i);
    if (sym == null) {
      return m.Icon(i,
          size: size,
          fill: fill,
          weight: weight,
          grade: grade,
          opticalSize: opticalSize,
          color: color,
          shadows: shadows,
          semanticLabel: semanticLabel,
          textDirection: textDirection,
          applyTextScaling: applyTextScaling,
          blendMode: blendMode,
          fontWeight: fontWeight);
    }
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    var c = color ?? theme.color ?? const Color(0xFF000000);
    if (color == null && theme.opacity != null && theme.opacity != 1) c = c.withValues(alpha: c.a * theme.opacity!);
    // a symbol is drawn as Apple draws it beside text: its point size a little under the box
    final pt = s * 0.84;
    final w = sym.$2 * pt, h = sym.$3 * pt;
    Widget img = RawImage(image: sym.$1, width: w, height: h, color: c, colorBlendMode: BlendMode.srcIn, fit: BoxFit.fill, filterQuality: FilterQuality.medium);
    final dir = textDirection ?? Directionality.maybeOf(context);
    if (i!.matchTextDirection && dir == TextDirection.rtl) {
      img = Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(-1, 1, 1), child: img);
    }
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          width: s,
          height: s,
          child: OverflowBox(minWidth: 0, minHeight: 0, maxWidth: math.max(s, w), maxHeight: math.max(s, h), child: Center(child: img)),
        ),
      ),
    );
  }
}

