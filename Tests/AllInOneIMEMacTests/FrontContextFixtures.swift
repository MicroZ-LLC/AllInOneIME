/// Accessibility trees read from real apps on 2026-12-05 for the on-screen check of the window in front (0.7.7,
/// revision 7), as `FixtureTree` reads them, minimised and redacted: every text only as its shape (`T<length>|nl=<line
/// breaks>`); roles, subroles, DOM classes (the long ones cut to what tells the element) and frames as read; the DOM ids
/// of a workspace's conversations and the times in message ids replaced by made-up ones. No text of anyone's.
enum FrontContextFixtures {
    /// Slack's main window, a self-DM with four messages, the composer focused: one web area holding the top bar, the tab
    /// rail, the sidebar (here the DMs page: another conversation's row, its sender, time and preview), a resizer, and
    /// the conversation's pane: its header, its tabs, screen-reader texts, the message list (the foreword, a day's
    /// pinned date and divider before each message, a spacer at the end) and the composer under it.
    static let slack = """
    AXWindow/AXStandardWindow (135,95,1200,800) title=T39|nl=0
      AXScrollArea (135,95,1200,800)
        AXWebArea (135,95,1200,800) title=T39|nl=0 url=T44|nl=0
          AXGroup dom=p-client_container (135,95,1200,800)
            AXToolbar dom=p-ia4_top_nav (135,95,1200,40) title=T6|nl=0 desc=T6|nl=0
              AXButton dom=p-ia4_history_buttons__button (376,102,27,26) title=T9|nl=0 desc=T9|nl=0
              AXButton dom=p-top_nav__search (475,101,522,28) title=T20|nl=0
            AXGroup/AXTabPanel dom=p-client_workspace_wrapper (135,135,1200,760) title=T11|nl=0 desc=T11|nl=0
              AXGroup dom=p-tab_rail (135,135,70,760)
                AXTabGroup dom=p-tab_rail__tab_menu (144,196,52,509) title=T11|nl=0 desc=T11|nl=0
                  AXRadioButton/AXTabButton dom=p-tab_rail__button id=home (144,264,52,68) val=- title=T2|nl=0 desc=T2|nl=0
                    AXGroup dom=p-tab_rail__button__label (159,312,22,12)
                      AXStaticText (159,310,22,16) val=T2|nl=0
                  AXRadioButton/AXTabButton dom=p-tab_rail__button id=dms (144,332,52,68) val=- title=T2|nl=0 desc=T2|nl=0
                    AXGroup dom=p-tab_rail__button__label (159,380,22,12)
                      AXStaticText (159,378,22,16) val=T2|nl=0
                  AXSplitter dom=c-tabs__tab_menu--tab_separator (157,632,26,1)
                  AXRadioButton/AXTabButton dom=p-tab_rail__button id=admin (144,637,52,68) val=- title=T3|nl=0 desc=T3|nl=0
                    AXGroup dom=p-tab_rail__button__label (154,685,33,12)
                      AXStaticText (154,683,33,16) val=T3|nl=0
              AXGroup dom=p-client_workspace (205,135,1130,760)
                AXGroup/AXTabPanel dom=p-client_workspace--including_tab_rail (205,135,1126,756) title=T2|nl=0 desc=T2|nl=0
                  AXGroup/AXApplicationGroup dom=p-view_contents.p-view_contents--sidebar (205,135,428,756) title=T2|nl=0 desc=T2|nl=0
                    AXToolbar dom=p-ia4_sidebar_header (205,135,428,49) title=T2|nl=0 desc=T2|nl=0
                      AXPopUpButton dom=p-ia4_sidebar_header__title (213,144,74,31) title=T2|nl=0
                      AXCheckBox/AXToggleButton dom=c-toggle_button (527,151,64,18) val=- title=T13|nl=0 desc=T13|nl=0
                    AXGroup dom=p-dms_tab_page__search (213,184,412,28)
                      AXComboBox dom=input id=dms_tab_page__destination (246,185,370,17) val=T3|nl=0 title=T4|nl=0 desc=T4|nl=0
                        AXStaticText (324,212,0,0) val=T1|nl=0
                    AXGroup dom=p-recent_page (205,216,428,667)
                      AXList/AXContentList dom=c-virtual_list__scroll_container (205,216,428,118) title=T2|nl=0 desc=T2|nl=0
                        AXGroup dom=c-virtual_list__item id=D00EXAMPLE1 (205,217,428,97) title=T129|nl=0 desc=T129|nl=0
                          AXGroup/AXDocument dom=c-message_kit__hover.p-activity_ia4_page__item_container (205,217,428,97)
                            AXGroup dom=p-dms_channel (205,217,428,97)
                              AXImage (243,255,20,20) title=T9|nl=0 desc=T9|nl=0 help=T9|nl=0
                              AXStaticText (265,229,96,23) val=T13|nl=0
                              AXStaticText (361,229,4,23) val=T1|nl=0
                              AXStaticText (364,229,46,23) val=T3|nl=0
                              AXGroup dom=p-dms_channel__meta (551,231,66,17)
                                AXStaticText (551,230,66,19) val=T9|nl=0
                              AXGroup (265,252,352,45)
                                AXStaticText (265,252,30,22) val=T2|nl=0
                                AXStaticText (265,252,331,45) val=T49|nl=0
                  AXSlider dom=p-resizer__input (205,135,1,1) val=- title=T3|nl=0 desc=T3|nl=0
                  AXGroup/AXApplicationDialog dom=p-view_contents.p-view_contents--primary (633,135,698,756) title=T19|nl=0 desc=T19|nl=0
                    AXToolbar dom=p-view_header (633,135,698,49) title=T6|nl=0 desc=T6|nl=0
                      AXButton dom=p-view_header__channel_title (683,145,160,30) title=T19|nl=0 desc=T19|nl=0
                      AXButton dom=p-view_header__huddle (1225,146,28,28) title=T6|nl=0 desc=T6|nl=0
                    AXTabGroup dom=draggable_tabs_container (649,184,670,38) title=T15|nl=0 desc=T15|nl=0
                      AXRadioButton/AXTabButton dom=channel_tab id=channel (649,184,62,38) val=- title=T2|nl=0
                        AXGroup dom=channel_tab_label (649,185,62,36)
                          AXStaticText (677,193,26,20) val=T2|nl=0
                      AXRadioButton/AXTabButton dom=channel_tab id=channel_canvas (715,184,88,38) val=- title=T4|nl=0
                        AXGroup dom=channel_tab_label (715,185,88,36)
                          AXStaticText (743,193,52,20) val=T4|nl=0
                    AXGroup dom=sr-only id=sr_channel_tab_canvas (632,135,1,1)
                      AXStaticText (632,135,1,1) val=T2|nl=0
                    AXGroup dom=sr-only id=sr_channel_tab_list (632,135,1,1)
                      AXStaticText (632,135,1,1) val=T2|nl=0
                    AXGroup dom=p-file_drag_drop__container (633,222,698,669)
                      AXGroup dom=p-workspace__primary_view_body (633,222,698,535)
                        AXGroup dom=p-message_pane (633,214,698,543)
                          AXGroup/AXEmptyGroup dom=p-message_pane__unread_banner (982,228,349,529)
                          AXGroup dom=c-scrollbar__hider (633,214,698,543)
                            AXList/AXContentList dom=sr-only (633,755,1,2) title=T22|nl=0 desc=T22|nl=0
                              AXGroup dom=c-virtual_list__item id=message-list_0000000000.000001 (633,214,698,70)
                                AXButton dom=p-message_pane__foreword__title (767,214,177,1) title=T16|nl=0
                                AXImage dom=is-inline (944,214,20,1) title=T9|nl=0 desc=T9|nl=0 help=T9|nl=0
                                AXGroup dom=p-message_pane__foreword__description (653,214,658,2)
                                  AXStaticText (653,214,124,1) val=T7|nl=0
                                  AXStaticText (653,214,652,1) val=T54|nl=0
                                AXButton dom=p-message_pane__foreword__button (653,231,116,37) title=T6|nl=0
    \(day(283, id: "1700000000000"))
    \(message(332, id: "1700001000.000100"))
    \(day(408, id: "1700086400000"))
    \(message(457, id: "1700087000.000200"))
    \(day(532, id: "1700172800000"))
    \(message(581, id: "1700173000.000300"))
    \(message(657, id: "1700173100.000400"))
                              AXGroup dom=c-virtual_list__item id=message-list_bottomSpacer (633,732,698,25)
                          AXGroup dom=c-scrollbar__bar (1319,361,8,388)
                      AXGroup dom=p-message_pane_input (633,749,698,142)
                        AXGroup/AXEmptyGroup dom=p-message_pane_input_inner_top (653,749,658,0)
                        AXGroup/AXApplicationGroup dom=c-texty_input_unstyled__container (653,749,658,118) title=T3|nl=0 desc=T3|nl=0
                          AXGroup dom=c-basic_container__body (654,750,656,116)
                            AXToolbar dom=c-wysiwyg_container__formatting (654,750,656,38) title=T2|nl=0 desc=T2|nl=0
                              AXGroup dom=p-texty_sticky_formatting_bar (658,754,648,30)
                                AXCheckBox/AXToggleButton dom=c-wysiwyg_container__button (658,756,28,28) val=- title=T2|nl=0 desc=T2|nl=0
                                AXPopUpButton dom=c-wysiwyg_container__button (786,756,44,28) title=T2|nl=0 desc=T2|nl=0
                            AXGroup dom=c-texty_input_unstyled (654,788,656,38)
                              AXTextArea dom=ql-editor.ql-blank (654,788,656,38) val=T1|nl=1 title=T19|nl=0 desc=T19|nl=0 <== FOCUSED
                                AXGroup/AXEmptyGroup (666,796,632,22)
                            AXToolbar dom=c-wysiwyg_container__footer (654,826,656,40) title=T5|nl=0 desc=T5|nl=0
                              AXPopUpButton dom=c-wysiwyg_container__button (660,832,28,28) title=T2|nl=0 desc=T2|nl=0
                              AXButton dom=c-wysiwyg_container__button (722,832,28,28) title=T2|nl=0 desc=T2|nl=0
                              AXButton dom=c-wysiwyg_container__send_button (1244,832,32,28) title=T4|nl=0 desc=T4|nl=0
    """

    /// A day's pinned date (its id the day in milliseconds and the conversation's id) and its divider, at `y`.
    private static func day(_ y: Int, id: String) -> String {
        """
                                  AXGroup dom=c-virtual_list__item.c-virtual_list__item--sticky id=message-list_\(id).D00EXAMPLE0 (633,\(y),698,10)
                                    AXGroup dom=c-message_list__day_divider__label (633,\(y + 14),698,10)
                                      AXPopUpButton dom=c-message_list__day_divider__label__pill (909,\(y + 14),146,29) title=T5|nl=0 desc=T5|nl=0
                                  AXGroup dom=c-virtual_list__item id=message-list_\(id)divider (633,\(y + 9),698,41)
                                    AXGroup/AXEmptyGroup dom=c-message_list__day_divider (633,\(y + 9),698,41)
                                      AXGroup/AXEmptyGroup dom=c-message_list__day_divider__line (633,\(y + 28),698,2)
        """
    }

    /// A message's row at `y` (its id its time): the sender (a button's title), a separator, the time (a link), and the
    /// text: a sentence, a link that shows it again (the link's text is the sentence's), and a last character.
    private static func message(_ y: Int, id: String) -> String {
        """
                                  AXGroup dom=c-virtual_list__item id=message-list_\(id) (633,\(y),698,76)
                                    AXGroup/AXDocument dom=c-message_kit__hover (633,\(y),698,76)
                                      AXGroup dom=c-message_kit__actions.c-message_kit__actions--default (633,\(y),698,76)
                                        AXButton dom=c-message__sender_button (697,\(y + 4),97,23) title=T13|nl=0
                                        AXStaticText (794,\(y + 4),8,23) val=T2|nl=0
                                        AXLink dom=c-link.c-timestamp (802,\(y + 8),58,18) title=T21|nl=0 desc=T21|nl=0 url=T68|nl=0
                                          AXStaticText (802,\(y + 8),58,18) val=T8|nl=0
                                        AXGroup dom=p-rich_text_section (697,\(y + 27),614,45)
                                          AXStaticText (697,\(y + 27),300,23) val=T49|nl=0
                                          AXLink dom=c-link (697,\(y + 27),480,45) title=T49|nl=0 desc=T49|nl=0 url=T49|nl=0
                                            AXStaticText (697,\(y + 27),480,45) val=T49|nl=0
                                          AXStaticText (866,\(y + 49),5,23) val=T1|nl=0
        """
    }

    /// TextEdit's document window, its text area focused: the text in a scroll area with a ruler, the format bar (style
    /// and alignment segments, buttons, pop-ups, the font size's combo box), the window's buttons, and the title bar's
    /// text (the window's title).
    static let textEdit = """
    AXWindow/AXStandardWindow (146,72,586,488) title=T11|nl=0
      AXScrollArea (146,140,586,420)
        AXTextArea (146,172,586,382) val=T4|nl=0 <== FOCUSED
        AXScrollBar (153,542,573,19) val=-
        AXScrollBar (714,171,19,383) val=-
        AXRuler (146,140,586,32)
          AXRulerMarker (147,149,9,6) val=-
          AXRulerMarker (723,149,9,6) val=-
          AXRulerMarker (187,146,6,9) val=-
      AXGroup (146,104,586,36) desc=T10|nl=0
        AXGroup (153,111,88,22)
          AXCheckBox/AXSegment (154,113,22,20) val=- desc=T4|nl=0 help=T9|nl=0
          AXCheckBox/AXSegment (176,113,22,20) val=- desc=T6|nl=0 help=T14|nl=0
        AXButton (244,111,22,22) val=T5|nl=0 desc=T10|nl=0 help=T30|nl=0
        AXButton (269,111,22,22) val=T5|nl=0 desc=T21|nl=0 help=T41|nl=0
        AXPopUpButton (294,111,82,22) val=T11|nl=0 desc=T8|nl=0 help=T19|nl=0
        AXPopUpButton (379,111,82,22) val=T7|nl=0 desc=T5|nl=0 help=T16|nl=0
        AXComboBox (464,111,52,22) val=T2|nl=0 desc=T9|nl=0 help=T17|nl=0
          AXButton (492,115,20,14) desc=T9|nl=0
        AXGroup (519,111,98,22)
          AXCheckBox/AXSegment (520,113,25,20) val=- desc=T10|nl=0 help=T18|nl=0
          AXCheckBox/AXSegment (544,113,25,20) val=- desc=T12|nl=0 help=T11|nl=0
        AXMenuButton (620,111,48,22) desc=T10|nl=0 help=T26|nl=0
        AXPopUpButton (671,111,53,22) val=T3|nl=0 desc=T12|nl=0 help=T26|nl=0
      AXButton/AXCloseButton (154,80,16,16)
      AXButton/AXFullScreenButton (200,80,16,16) help=T49|nl=0
      AXButton/AXMinimizeButton (177,80,16,16)
      AXMenuButton (322,79,12,18) desc=T16|nl=0
      AXImage (227,78,18,18) title=T11|nl=0
      AXStaticText (246,80,77,16) val=T11|nl=0
    """
}
