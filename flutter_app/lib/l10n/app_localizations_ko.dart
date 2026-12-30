// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class L10nKo extends L10n {
  L10nKo([String locale = 'ko']) : super(locale);

  @override
  String get appTitle => 'Tichu Online';

  @override
  String get languageAuto => '자동 (시스템 언어)';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageKorean => '한국어';

  @override
  String get languageGerman => 'Deutsch';

  @override
  String get settingsTitle => '설정';

  @override
  String get settingsLanguage => '언어';

  @override
  String get settingsAppIcon => '앱 아이콘';

  @override
  String get settingsAppIconAndroidHint => '홈 화면으로 나가면 바뀌어요. 그때 앱이 종료될 수 있어요.';

  @override
  String get settingsAppIconFailed => '아이콘을 바꾸지 못했어요';

  @override
  String get settingsAppIconDefault => '기본';

  @override
  String get settingsAppIconGold => '골드';

  @override
  String get settingsAppIconOrange => '주황';

  @override
  String get settingsAppIconSwift => '번개';

  @override
  String get settingsAppIconLucky => '복덩이';

  @override
  String get settingsAppIconCrest => '문장';

  @override
  String get settingsAppIconHand => '손패';

  @override
  String get settingsAppIconFour => '특수 카드';

  @override
  String get settingsAppIconClub => '민트';

  @override
  String get settingsAppInfo => '앱 정보';

  @override
  String get settingsAppVersion => '앱 버전';

  @override
  String get settingsCurrentVersion => '현재 버전';

  @override
  String get settingsNotLatestVersion => '최신 버전이 아닙니다';

  @override
  String get settingsUpdate => '업데이트';

  @override
  String get settingsLogout => '로그아웃';

  @override
  String get settingsLogoutConfirm => '로그아웃하시겠어요?';

  @override
  String get settingsDeleteAccount => '회원탈퇴';

  @override
  String get settingsDeleteAccountConfirm => '정말 탈퇴하시겠습니까?\n모든 데이터가 삭제됩니다.';

  @override
  String get settingsNickname => '닉네임';

  @override
  String get settingsSocialLink => '소셜 연동';

  @override
  String get settingsTermsOfService => '이용약관';

  @override
  String get settingsPrivacyPolicy => '개인정보처리방침';

  @override
  String get settingsNotices => '공지사항';

  @override
  String get legalContents => '목차';

  @override
  String get settingsGeneralSection => '일반';

  @override
  String get settingsNewsSection => '소식';

  @override
  String get settingsMyProfile => '내 프로필';

  @override
  String get settingsTheme => '테마';

  @override
  String get settingsSound => '사운드';

  @override
  String get settingsAdminCenter => '관리자 센터';

  @override
  String get commonOk => '확인';

  @override
  String get commonCancel => '취소';

  @override
  String get kickAfkAction => '강퇴';

  @override
  String kickAfkConfirmTitleOffline(String nickname) {
    return '연결이 끊긴 $nickname님을 강퇴할까요?';
  }

  @override
  String kickAfkConfirmTitleIdle(String nickname) {
    return '응답이 없는 $nickname님을 강퇴할까요?';
  }

  @override
  String get kickAfkConfirmBody =>
      '빈자리는 봇이 이어받고 게임은 그대로 진행됩니다. 강퇴된 분에게는 중도탈주가 기록됩니다.';

  @override
  String get kickAfkConfirmAction => '강퇴하기';

  @override
  String get commonTotal => '합계';

  @override
  String get commonSave => '저장';

  @override
  String get commonClose => '닫기';

  @override
  String get commonDelete => '삭제';

  @override
  String get commonConfirm => '확인';

  @override
  String get commonLink => '연동';

  @override
  String get commonError => '오류';

  @override
  String get settingsHeaderTitle => '설정';

  @override
  String get settingsNotificationsSection => '알림';

  @override
  String get settingsPushNotifications => '푸시 알림';

  @override
  String get settingsPushNotificationsDesc => '전체 알림을 켜고 끕니다';

  @override
  String get settingsInquiryNotifications => '문의 알림';

  @override
  String get settingsInquiryNotificationsDesc => '새 문의가 들어오면 푸시를 받습니다';

  @override
  String get settingsReportNotifications => '신고 알림';

  @override
  String get settingsReportNotificationsDesc => '새 신고가 들어오면 푸시를 받습니다';

  @override
  String get settingsPaymentNotifications => '결제 알림';

  @override
  String get settingsPaymentNotificationsDesc => '유저 결제·환불이 발생하면 푸시를 받습니다';

  @override
  String get settingsAdminSection => '관리자';

  @override
  String get settingsAdminCenterDesc => '문의, 신고, 유저, 활성 유저를 확인합니다';

  @override
  String get settingsAccountSection => '계정';

  @override
  String get settingsProfileSubtitle => '레벨, 전적, 최근 매치 보기';

  @override
  String settingsSocialLinked(String provider) {
    return '$provider 연동됨';
  }

  @override
  String get settingsNoLinkedAccount => '연동된 계정 없음 (랭크전 이용 불가)';

  @override
  String get settingsInquirySection => '문의';

  @override
  String get settingsSubmitInquiry => '문의하기';

  @override
  String get settingsInquiryHistory => '문의 내역';

  @override
  String get settingsAccountManagement => '계정 관리';

  @override
  String get settingsDeleteAccountFailed => '탈퇴를 처리하지 못했습니다. 다시 시도해 주세요.';

  @override
  String get settingsDeleteAccountWithdraw => '탈퇴';

  @override
  String get settingsLinkComplete => '연동이 완료되었습니다';

  @override
  String settingsLinkFailed(String error) {
    return '연동 실패: $error';
  }

  @override
  String get noticeTitle => '공지사항';

  @override
  String get noticeEmpty => '등록된 공지사항이 없습니다';

  @override
  String get noticeRetry => '다시 시도';

  @override
  String get noticeCategoryRelease => '릴리즈';

  @override
  String get noticeCategoryUpdate => '업데이트';

  @override
  String get noticeCategoryPreview => '업데이트 예고';

  @override
  String get noticeCategoryGeneral => '공지';

  @override
  String get inquiryTitle => '문의하기';

  @override
  String get inquiryCategory => '카테고리';

  @override
  String get inquiryCategoryBug => '버그 신고';

  @override
  String get inquiryCategorySuggestion => '건의사항';

  @override
  String get inquiryCategoryPayment => '결제/환불';

  @override
  String get inquiryCategoryOther => '기타';

  @override
  String get inquiryFieldTitle => '제목';

  @override
  String get inquiryFieldTitleHint => '제목을 입력해주세요';

  @override
  String get inquiryFieldContent => '내용';

  @override
  String get inquiryFieldContentHint => '내용을 입력해주세요';

  @override
  String get inquiryPhotoLabel => '사진 첨부 (선택, 최대 3장)';

  @override
  String get inquiryPhotoAdd => '사진 추가';

  @override
  String get inquiryPhotoUploading => '사진을 올리는 중입니다. 잠시만 기다려 주세요';

  @override
  String get inquiryPhotoFailed => '사진을 올리지 못했습니다. 다시 시도해 주세요';

  @override
  String get inquiryPhotoUnavailable => '지금은 사진을 첨부할 수 없습니다';

  @override
  String get inquiryPhotoDailyLimit => '오늘 올릴 수 있는 사진 수를 넘었습니다';

  @override
  String get inquirySubmit => '제출';

  @override
  String get inquirySubmitted => '문의가 접수되었습니다';

  @override
  String get inquiryHistoryTitle => '문의 내역';

  @override
  String get inquiryEmpty => '등록된 문의가 없습니다';

  @override
  String get inquiryStatusResolved => '답변완료';

  @override
  String get inquiryStatusPending => '대기 중';

  @override
  String get inquiryAnswerLabel => '답변';

  @override
  String inquiryAnswerDate(String date) {
    return '답변일: $date';
  }

  @override
  String get inquiryNoAnswer => '아직 답변이 등록되지 않았습니다.';

  @override
  String get linkDialogTitle => '소셜 계정 연동';

  @override
  String get linkDialogContent => '연동할 소셜 계정을 선택하세요';

  @override
  String get textViewLoadFailed => '내용을 불러올 수 없습니다.';

  @override
  String get loginEnterUsername => '아이디를 입력하세요';

  @override
  String get loginEnterPassword => '비밀번호를 입력하세요';

  @override
  String get loginFailed => '로그인 실패';

  @override
  String loginSocialFailed(String error) {
    return '소셜 로그인 실패: $error';
  }

  @override
  String get loginSocialFailedGeneric => '소셜 로그인 실패';

  @override
  String get loginSubtitle => '팀 카드게임';

  @override
  String get loginTagline => '빠르게 다시 접속하고,\n불필요한 화면 왕복 없이 바로 게임으로 돌아가세요.';

  @override
  String get loginUsernameHint => '아이디';

  @override
  String get loginPasswordHint => '비밀번호';

  @override
  String get loginButton => '로그인';

  @override
  String get loginRegisterButton => '회원가입';

  @override
  String get loginQuickLogin => '간편 로그인';

  @override
  String get loginAutoLoginFailed => '자동 로그인에 실패했습니다';

  @override
  String get loginCheckSavedInfo => '저장된 로그인 정보를 다시 확인해주세요.';

  @override
  String get loginRetry => '다시 시도';

  @override
  String get loginManual => '직접 로그인';

  @override
  String get loginAutoLoggingIn => '자동 로그인 중...';

  @override
  String get loginLoggingIn => '로그인 중...';

  @override
  String get loginVerifyingAccount => '계정 정보를 확인하고 있습니다.';

  @override
  String get loginRegistrationComplete => '회원가입이 완료되었습니다. 로그인해주세요.';

  @override
  String get loginNicknameEmpty => '닉네임을 입력해주세요';

  @override
  String get loginNicknameLength => '닉네임은 2~10자여야 합니다';

  @override
  String get loginNicknameNoSpaces => '닉네임에 공백을 사용할 수 없습니다';

  @override
  String get loginServerUnavailable => '서버에 연결할 수 없습니다.';

  @override
  String get loginServerNoResponse => '서버 응답이 없습니다. 다시 시도해주세요.';

  @override
  String get loginUsernameMinLength => '아이디는 2글자 이상이어야 합니다';

  @override
  String get loginUsernameNoSpaces => '아이디에 공백을 사용할 수 없습니다';

  @override
  String get loginPasswordMinLength => '비밀번호는 4글자 이상이어야 합니다';

  @override
  String get loginPasswordMismatch => '비밀번호가 일치하지 않습니다';

  @override
  String get loginNicknameCheckRequired => '닉네임 중복 확인을 해주세요';

  @override
  String get loginServerTimeout => '서버 응답 시간 초과';

  @override
  String get loginRegisterTitle => '회원가입';

  @override
  String get loginUsernameLabel => '아이디';

  @override
  String get loginUsernameHintRegister => '2글자 이상, 공백 불가';

  @override
  String get loginPasswordLabel => '비밀번호';

  @override
  String get loginPasswordHintRegister => '4글자 이상';

  @override
  String get loginConfirmPasswordLabel => '비밀번호 확인';

  @override
  String get loginConfirmPasswordHint => '비밀번호를 다시 입력';

  @override
  String get loginSubmitRegister => '가입하기';

  @override
  String get loginNicknameLabel => '닉네임';

  @override
  String get loginNicknameHint => '2~10자, 공백 불가';

  @override
  String get loginCheckAvailability => '중복 확인';

  @override
  String get loginSetNicknameTitle => '닉네임 설정';

  @override
  String get loginSetNicknameDesc => '게임에서 사용할 닉네임을 설정해주세요';

  @override
  String get loginGetStarted => '시작하기';

  @override
  String get lobbyRoomInviteTitle => '방 초대';

  @override
  String lobbyRoomInviteMessage(String nickname) {
    return '$nickname님이 방에 초대했습니다!';
  }

  @override
  String get lobbyDecline => '거절';

  @override
  String get lobbyJoin => '참여';

  @override
  String get lobbyInviteFriendsTitle => '친구 초대';

  @override
  String get lobbyNoOnlineFriends => '초대 가능한 온라인 친구가 없습니다';

  @override
  String lobbyInviteSent(String nickname) {
    return '$nickname님에게 초대를 보냈습니다';
  }

  @override
  String get lobbyInvite => '초대';

  @override
  String get lobbySpectatorListTitle => '관전자 목록';

  @override
  String get lobbyNoSpectators => '관전 중인 사람이 없습니다';

  @override
  String get lobbyRoomSettingsTitle => '방 설정';

  @override
  String get lobbyEnterRoomTitle => '방 제목을 입력하세요';

  @override
  String get lobbyChange => '변경';

  @override
  String get lobbyCreateRoom => '새 방 만들기';

  @override
  String get lobbyCreateRoomSubtitle => '방 제목과 규칙을 정하면 바로 대기실이 열립니다.';

  @override
  String get lobbySelectGame => '게임 선택';

  @override
  String get lobbySelectGameDesc => '플레이할 게임을 선택합니다.';

  @override
  String get lobbyTichu => '티츄';

  @override
  String get lobbySkullKing => '스컬킹';

  @override
  String get lobbyMighty => '마이티';

  @override
  String get lobbyMaxPlayers => '최대 인원';

  @override
  String lobbyPlayerCount(int count) {
    return '$count명';
  }

  @override
  String get lobbyExpansionOptional => '확장팩 (선택)';

  @override
  String get lobbyExpansionDesc => '기본 룰 카드에 특수 카드를 추가합니다. 중복 선택 가능.';

  @override
  String get lobbyExpKraken => '크라켄';

  @override
  String get lobbyExpKrakenDesc => '트릭 무효화';

  @override
  String get lobbyExpWhiteWhale => '흰고래';

  @override
  String get lobbyExpWhiteWhaleDesc => '특수카드 무력화';

  @override
  String get lobbyExpLoot => '보물';

  @override
  String get lobbyExpLootDesc => '보너스 점수';

  @override
  String get lobbyBasicInfo => '기본 정보';

  @override
  String get lobbyBasicInfoDesc => '먼저 방 이름과 공개 여부를 정합니다.';

  @override
  String get lobbyRoomName => '방 이름';

  @override
  String get lobbyRandom => '랜덤';

  @override
  String get lobbyPrivateRoom => '비공개 방';

  @override
  String get lobbyPrivateRoomDescRanked => '랭크전에서는 비공개 방을 만들 수 없습니다.';

  @override
  String get lobbyPrivateRoomDesc => '초대한 사람이나 비밀번호를 아는 사람만 들어올 수 있습니다.';

  @override
  String get lobbyPasswordHint => '비밀번호 (4자 이상)';

  @override
  String get lobbyRanked => '랭크전';

  @override
  String get lobbyRankedDesc => '점수는 1000점 고정이며 비공개 설정은 자동으로 꺼집니다.';

  @override
  String get lobbyRankedDescSk => '비공개 설정은 자동으로 꺼집니다.';

  @override
  String get lobbyRankedDescMighty => '점수는 50점 고정이며 비공개 설정은 자동으로 꺼집니다.';

  @override
  String get lobbyGameSettings => '게임 설정';

  @override
  String get lobbyGameSettingsDescSk => '턴 시간을 정합니다.';

  @override
  String get lobbyGameSettingsDescTichu => '턴 시간과 목표 점수를 정합니다.';

  @override
  String get lobbyTimeLimit => '시간 제한';

  @override
  String get lobbySuffixSeconds => '초';

  @override
  String get lobbyTargetScore => '목표 점수';

  @override
  String get lobbySuffixPoints => '점';

  @override
  String get lobbyTimeLimitRange => '10~999';

  @override
  String get lobbyTargetScoreRange => '100~20000';

  @override
  String get lobbyTargetScoreRangeMighty => '10~500';

  @override
  String get lobbyTargetScoreFixed => '1000 (고정)';

  @override
  String get lobbyTargetScoreFixedMighty => '50 (고정)';

  @override
  String get lobbyRankedFixedScoreInfo => '랭크전은 목표 점수 1000점으로 고정됩니다.';

  @override
  String get lobbyRankedInfoSk => '랭크전은 비공개 방을 사용할 수 없습니다.';

  @override
  String get lobbyRankedInfoMighty =>
      '랭크전은 목표 점수 50점으로 고정되며 비공개 방을 사용할 수 없습니다.';

  @override
  String get lobbyNormalSettingsInfo =>
      '시간 제한은 10~999초, 목표 점수는 100~20000점까지 설정할 수 있습니다.';

  @override
  String get lobbyNormalSettingsInfoMighty =>
      '시간 제한은 10~999초, 목표 점수는 10~500점까지 설정할 수 있습니다.';

  @override
  String get lobbyNormalSettingsInfoTimeOnly => '시간 제한은 10~999초까지 설정할 수 있습니다.';

  @override
  String get lobbyEnterRoomName => '방 이름을 입력해주세요.';

  @override
  String get lobbyPasswordTooShort => '비밀번호는 4자 이상이어야 합니다.';

  @override
  String get lobbyDuplicateLoginKicked => '다른 기기에서 로그인되어 로그아웃되었습니다';

  @override
  String get lobbyRoomListTitle => '게임 방 리스트';

  @override
  String get lobbyEmptyRoomList => '방이 없어요!\n지금 바로 만들어볼까요?';

  @override
  String get lobbySkullKingBadge => '스컬킹';

  @override
  String get lobbyMightyBadge => '마이티';

  @override
  String get lobbyTichuBadge => '티츄';

  @override
  String lobbyRoomTimeSec(int seconds) {
    return '$seconds초';
  }

  @override
  String lobbyRoomTimeAndScore(int seconds, int score) {
    return '$seconds초 · $score점';
  }

  @override
  String get lobbyExpKrakenShort => '크라켄';

  @override
  String get lobbyExpWhaleShort => '흰고래';

  @override
  String get lobbyExpLootShort => '보물';

  @override
  String lobbyInProgress(int count) {
    return '관전 $count';
  }

  @override
  String get lobbySocialLinkRequired => '소셜 연동 필요';

  @override
  String get lobbySocialLinkRequiredDesc =>
      '랭크전은 소셜 계정 연동이 필요합니다.\n설정 > 소셜 연동에서 Google 또는 Kakao 계정을 연동해주세요.';

  @override
  String get lobbyJoinPrivateRoom => '비공개 방 입장';

  @override
  String get lobbyEnter => '입장';

  @override
  String get lobbySpectatePrivateRoom => '비공개 방 관전';

  @override
  String get lobbySpectate => '관전';

  @override
  String get lobbyPassword => '비밀번호';

  @override
  String get lobbyMessageHint => '메시지 입력...';

  @override
  String get lobbyChat => '채팅';

  @override
  String get lobbyViewProfile => '프로필 보기';

  @override
  String get lobbyAddFriend => '친구 추가';

  @override
  String get lobbyUnblock => '차단 해제';

  @override
  String get lobbyBlock => '차단하기';

  @override
  String get lobbyUnblocked => '차단이 해제되었습니다';

  @override
  String get lobbyBlocked => '차단되었습니다';

  @override
  String get lobbyFriendRequestSent => '친구 요청을 보냈습니다';

  @override
  String get lobbyReport => '신고하기';

  @override
  String get lobbyWaitingRoomTools => '대기실 도구';

  @override
  String get lobbyWaitingRoomToolsDesc => '게임 준비와 직접 관련 없는 기능은 여기에서 확인할 수 있어요.';

  @override
  String get lobbyFriendsDm => '친구 / DM';

  @override
  String lobbyUnreadDmCount(int count) {
    return '읽지 않은 요청과 DM이 $count개 있어요.';
  }

  @override
  String get lobbyFriendsDmDesc => '친구 목록과 DM 대화를 확인할 수 있어요.';

  @override
  String lobbyCurrentSpectators(int count) {
    return '현재 관전자 $count명을 확인할 수 있어요.';
  }

  @override
  String get lobbyMore => '더보기';

  @override
  String get lobbyRoomSettings => '방 설정';

  @override
  String get lobbySkullKingRanked => '스컬킹 - 랭크전';

  @override
  String get lobbyTichuRanked => '티츄 - 랭크전';

  @override
  String get lobbyMightyRanked => '마이티 - 랭크전';

  @override
  String get lobbyTichuRandomSeating => '티츄 - 랜덤팀';

  @override
  String get lobbyRandomSeatingOn => '랜덤팀';

  @override
  String get lobbyRandomSeatingOff => '고정팀';

  @override
  String lobbySkullKingPlayers(int count) {
    return '스컬킹 · $count인';
  }

  @override
  String get lobbyStartGame => '게임 시작';

  @override
  String get lobbyMatchIncoming => '서버 업데이트로 인해 다음 라운드에 자동 합류됩니다';

  @override
  String get lobbyReady => '준비';

  @override
  String get lobbyReadyDone => '준비완료!';

  @override
  String lobbyReportTitle(String nickname) {
    return '$nickname 신고';
  }

  @override
  String get lobbyReportWarning => '신고는 운영팀이 확인합니다.\n허위 신고는 제재될 수 있어요.';

  @override
  String get lobbySelectReason => '사유 선택';

  @override
  String get lobbyReportDetailHint => '상세 사유를 입력해주세요 (선택)';

  @override
  String get lobbyReportReasonAbuse => '욕설/비방';

  @override
  String get lobbyReportReasonSpam => '도배/스팸';

  @override
  String get lobbyReportReasonNickname => '부적절한 닉네임';

  @override
  String get lobbyReportReasonPhoto => '부적절한 프로필 사진';

  @override
  String get lobbyReportReasonGameplay => '게임 방해';

  @override
  String get lobbyReportReasonOther => '기타';

  @override
  String get lobbyProfileNotFound => '프로필을 찾을 수 없습니다';

  @override
  String get lobbyMyProfile => '내 프로필';

  @override
  String get lobbyPlayerProfile => '플레이어 프로필';

  @override
  String get lobbyAlreadyFriend => '이미 친구';

  @override
  String get lobbyRequestPending => '요청 중';

  @override
  String get lobbyTichuSeasonRanked => '티츄 시즌 랭킹전';

  @override
  String get lobbySkullKingSeasonRanked => '스컬킹 시즌 랭킹전';

  @override
  String get lobbyTichuRecord => '티츄 전적';

  @override
  String get lobbySkullKingRecord => '스컬킹 전적';

  @override
  String get lobbyLoveLetterRecord => '러브레터 전적';

  @override
  String get lobbyStatRecord => '전적';

  @override
  String get lobbyStatWinRate => '승률';

  @override
  String lobbyRecordFormat(int games, int wins, int losses) {
    return '$games전 $wins승 $losses패';
  }

  @override
  String lobbyRecentMatches(int count) {
    return '최근 전적 ($count)';
  }

  @override
  String get lobbyRecentMatchesTitle => '최근 전적';

  @override
  String get profileMatchHistoryTitle => '전적 히스토리';

  @override
  String get profileOutcomeWin => '승리';

  @override
  String get profileOutcomeLoss => '패배';

  @override
  String get profileOutcomeDraw => '무승부';

  @override
  String get profileOutcomeDesertion => '탈주';

  @override
  String get profileOutcomeMidLeave => '중도탈주';

  @override
  String lobbyRecentMatchesDesc(int count) {
    return '최근 $count경기 결과를 확인할 수 있습니다.';
  }

  @override
  String get lobbySeeMore => '더보기';

  @override
  String get lobbyNoRecentMatches => '최근 전적이 없습니다';

  @override
  String get lobbyMatchDesertion => '탈';

  @override
  String get lobbyMatchDraw => '무';

  @override
  String get lobbyMatchWin => '승';

  @override
  String get lobbyMatchLoss => '패';

  @override
  String get lobbyMatchTypeSkullKing => '스컬킹';

  @override
  String get lobbyMatchTypeLoveLetter => '러브레터';

  @override
  String get lobbyMatchTypeRanked => '랭크';

  @override
  String get lobbyMatchTypeNormal => '일반';

  @override
  String lobbyRankAndScore(String rank, int score) {
    return '$rank위 ($score점)';
  }

  @override
  String get lobbyMannerGood => '좋음';

  @override
  String get lobbyMannerNormal => '보통';

  @override
  String get lobbyMannerBad => '나쁨';

  @override
  String get lobbyMannerVeryBad => '아주 나쁨';

  @override
  String get lobbyMannerWorst => '최악';

  @override
  String lobbyManner(String label) {
    return '매너 $label';
  }

  @override
  String lobbyDesertions(int count) {
    return '탈주 $count';
  }

  @override
  String get lobbyKick => '강퇴';

  @override
  String lobbyKickConfirm(String playerName) {
    return '$playerName 님을 강퇴하시겠습니까?';
  }

  @override
  String get lobbyHost => '방장';

  @override
  String get lobbyBot => '봇';

  @override
  String get lobbyBotSpeedTitle => '봇 속도';

  @override
  String get lobbyBotSpeedFast => '빠름';

  @override
  String get lobbyBotSpeedNormal => '보통';

  @override
  String get lobbyBotSpeedSlow => '느림';

  @override
  String get lobbyBotStrategyTitle => '봇 전략';

  @override
  String get lobbyBotStrategyHeuristic => '휴리스틱';

  @override
  String get lobbyBotStrategyPimcPlay => 'PIMC (플레이)';

  @override
  String get lobbyBotStrategyPimcFull => 'PIMC (전체)';

  @override
  String get lobbyBotStrategyExpectimax => 'Expectimax';

  @override
  String get lobbyBotStrategyExpectimaxSmart => 'Expectimax+ (똑똑한 rollout)';

  @override
  String get lobbyBotStrategyMixexpectimax => '믹스 오라클 (룰 + Oracle)';

  @override
  String get lobbyAddBotDialogTitle => '봇 추가';

  @override
  String get lobbyAddBotConfirm => '추가';

  @override
  String get lobbyAddBotCancel => '취소';

  @override
  String get lobbyFillEmptyWithBots => '빈 자리 봇으로 채우기';

  @override
  String get lobbyEmptySlot => '[빈 자리]';

  @override
  String get lobbySlotBlocked => '[막힘]';

  @override
  String get lobbyMaintenanceDefault => '서버 점검 예정';

  @override
  String lobbyRoomInfoSk(int seconds, int players, int maxPlayers) {
    return '$seconds초 · $players/$maxPlayers명';
  }

  @override
  String lobbyRoomInfoTichu(int seconds, int score) {
    return '$seconds초 · $score점';
  }

  @override
  String get skGameRecoveringGame => '게임 복구 중...';

  @override
  String get skGameCheckingState => '게임 상태 확인 중...';

  @override
  String get skGameReloadingRoom => '방 정보를 다시 불러오는 중...';

  @override
  String get skGameLoadingState => '게임 상태를 불러오는 중...';

  @override
  String get skGameSpectatorWaitingTitle => '스컬킹 대기실 관전';

  @override
  String get skGameSpectatorWaitingDesc =>
      '게임 시작 전 방 상태를 보고 있습니다. 시작되면 관전 화면으로 자동 전환됩니다.';

  @override
  String get skGameHost => '방장';

  @override
  String get skGameReady => '준비 완료';

  @override
  String get skGameWaiting => '대기 중';

  @override
  String get skGameSpectatorStandby => '관전 대기';

  @override
  String get skGameSpectatorListTitle => '관전자 목록';

  @override
  String get skGameNoSpectators => '관전 중인 사람이 없습니다';

  @override
  String get skGameAlwaysAccept => '항상 승인';

  @override
  String get skGameAlwaysReject => '항상 거절';

  @override
  String skGameRoundTrick(int round, int trick) {
    return '$round라운드 $trick번째';
  }

  @override
  String get skGameSpectating => '관전';

  @override
  String skGameBiddingInProgress(String name) {
    return '승리 예측 진행 중 · 선: $name';
  }

  @override
  String skGamePlayerTurn(String name) {
    return '$name 차례';
  }

  @override
  String get skGameLeaveTitle => '게임 나가기';

  @override
  String get skGameLeaveConfirm => '정말 게임에서 나가시겠습니까?';

  @override
  String get skGameLeaveButton => '나가기';

  @override
  String skGameLeaderLabel(String name) {
    return '선 플레이어: $name';
  }

  @override
  String get skGameLeaderLabelShort => '선 플레이어';

  @override
  String get skGameMyTurn => '내 턴';

  @override
  String skGameWaitingFor(String name) {
    return '$name 대기';
  }

  @override
  String skGameSecondsShort(int seconds) {
    return '$seconds초';
  }

  @override
  String get skGameTapToRequestCards => '프로필을 탭하여 패 보기를 요청하세요';

  @override
  String skGameRequestingCardView(String name) {
    return '$name에게 패 보기 요청 중...';
  }

  @override
  String skGamePlayerHand(String name) {
    return '$name의 패';
  }

  @override
  String get skGameNoCards => '카드 없음';

  @override
  String skGameCardViewRejected(String name) {
    return '$name이(가) 요청을 거절했습니다. 다른 플레이어를 탭하세요.';
  }

  @override
  String skGameTimeout(String name) {
    return '$name 시간 초과!';
  }

  @override
  String skGameDesertionTimeout(String name) {
    return '$name 탈주! (시간 초과 3회)';
  }

  @override
  String skGameDesertionLeave(String name) {
    return '$name 님이 게임을 떠났습니다';
  }

  @override
  String skGameCardViewRequest(String name) {
    return '$name님이 패 보기를 요청했습니다';
  }

  @override
  String get skGameReject => '거부';

  @override
  String get skGameAllow => '허가';

  @override
  String get skGameChat => '채팅';

  @override
  String get skGameMessageHint => '메시지 입력...';

  @override
  String get skGameViewingMyHand => '내 패를 보는 중';

  @override
  String get skGameNoViewers => '보고 있는 사람 없음';

  @override
  String get skGameViewProfile => '프로필 보기';

  @override
  String get skGameBlock => '차단하기';

  @override
  String get skGameUnblock => '차단 해제';

  @override
  String get skGameScoreHistory => '점수 기록';

  @override
  String get skGameBiddingPhase => '승리 예측 중...';

  @override
  String get skGamePlayCard => '카드를 내주세요';

  @override
  String get skGameKrakenActivated => '🐙 크라켄 발동';

  @override
  String get skGameWhiteWhaleActivated => '🐋 흰고래 발동';

  @override
  String get skGameWhiteWhaleNullify => '🐋 흰고래 · 특수카드 무력화';

  @override
  String get skGameTrickVoided => '트릭 무효';

  @override
  String skGameLeadPlayer(String name) {
    return '$name 선 플레이어';
  }

  @override
  String skGameTrickWinner(String name) {
    return '$name 승리';
  }

  @override
  String get skGameCheckingCards => '카드 확인 중...';

  @override
  String skGameLootPending(int loot) {
    return '루트 +$loot — 둘 다 공약 성공 시';
  }

  @override
  String skGameBonusWithLoot(int bonus, int loot) {
    return '보너스 +$bonus (💰 +$loot)';
  }

  @override
  String skGameBonus(int bonus) {
    return '보너스 +$bonus';
  }

  @override
  String skGameBidDone(int bid) {
    return '승리예측: $bid승';
  }

  @override
  String get skGameWaitingOthers => '다른 플레이어 대기 중...';

  @override
  String get skGameBidPrompt => '이번 라운드에서 몇 번 승리할지 예측해보세요';

  @override
  String skGameBidSubmit(int bid) {
    return '$bid승 예측';
  }

  @override
  String get skGameSelectNumber => '숫자를 선택하세요';

  @override
  String get skGamePlayCardButton => '카드 내기';

  @override
  String get skGameSelectCard => '카드를 선택하세요';

  @override
  String get skGameReset => '초기화';

  @override
  String get skGameTigressEscape => '백기';

  @override
  String get skGameTigressPirate => '해적';

  @override
  String skGameRoundResult(int round) {
    return '$round라운드 결과';
  }

  @override
  String get skGameBidTricks => '예측/획득';

  @override
  String get skGameStatBid => '예측';

  @override
  String get skGameStatTricks => '획득';

  @override
  String get skGameStatScore => '점수';

  @override
  String get skGameBonusHeader => '보너스';

  @override
  String get skGameScoreHeader => '점수';

  @override
  String get skGameTotalScoreHeader => '총점';

  @override
  String get skGameNextRoundPreparing => '다음 라운드 준비 중...';

  @override
  String get skGameGameOver => '게임 종료';

  @override
  String skGameAutoReturnCountdown(int seconds) {
    return '$seconds초 후 대기실로 돌아갑니다';
  }

  @override
  String get skGameReturningToRoom => '대기실로 이동 중...';

  @override
  String get skGamePlayerProfile => '플레이어 프로필';

  @override
  String get skGameAlreadyFriend => '이미 친구';

  @override
  String get skGameRequestPending => '요청 중';

  @override
  String get skGameAddFriend => '친구 추가';

  @override
  String get skGameFriendRequestSent => '친구 요청을 보냈습니다';

  @override
  String get skGameBlockUser => '차단하기';

  @override
  String get skGameUnblockUser => '차단 해제';

  @override
  String get skGameUserBlocked => '차단되었습니다';

  @override
  String get skGameUserUnblocked => '차단이 해제되었습니다';

  @override
  String get skGameProfileNotFound => '프로필을 찾을 수 없습니다';

  @override
  String get skGameTichuRecord => '티츄 전적';

  @override
  String get skGameSkullKingRecord => '스컬킹 전적';

  @override
  String get skGameLoveLetterRecord => '러브레터 전적';

  @override
  String get skGameStatRecord => '전적';

  @override
  String get skGameStatWinRate => '승률';

  @override
  String skGameRecordFormat(int games, int wins, int losses) {
    return '$games전 $wins승 $losses패';
  }

  @override
  String get gameSparrowCall => '참새 콜';

  @override
  String get gameSelectNumberToCall => '부를 숫자를 선택하세요';

  @override
  String get gameNoCall => '콜 안 함';

  @override
  String get gameCancelPickAnother => '취소하고 다른 카드 고르기';

  @override
  String get gameRestoringGame => '게임 복구 중...';

  @override
  String get gameCheckingState => '게임 상태 확인 중...';

  @override
  String get gameRecheckingRoomState => '현재 방 상태를 다시 확인하고 있습니다.';

  @override
  String get gameReloadingRoom => '방 정보를 다시 불러오는 중...';

  @override
  String get gameWaitForRestore => '잠시만 기다리면 현재 게임 상태로 복구됩니다.';

  @override
  String get gamePreparingScreen => '게임 화면 준비 중...';

  @override
  String get gameAdjustingScreen => '화면 전환 상태를 다시 맞추고 있습니다.';

  @override
  String get gameTransitioningScreen => '게임 화면 전환 중...';

  @override
  String get gameRecheckingDestination => '현재 목적지 상태를 다시 확인하고 있습니다.';

  @override
  String get gameSoundEffects => '효과음';

  @override
  String get gameChat => '채팅';

  @override
  String get gameMessageHint => '메시지 입력...';

  @override
  String get gameMyProfile => '내 프로필';

  @override
  String get gamePlayerProfile => '플레이어 프로필';

  @override
  String get gameAlreadyFriend => '친구';

  @override
  String get gameAlreadyFriendToast => '이미 친구입니다';

  @override
  String get gameRequestPending => '요청 중';

  @override
  String get gameCancelFriendRequestTooltip => '요청 취소';

  @override
  String get gameFriendRequestCancelled => '친구 요청을 취소했습니다';

  @override
  String get gameAddFriend => '친구';

  @override
  String get gameFriendRequestSent => '친구 요청을 보냈습니다';

  @override
  String get gameUnblock => '해제';

  @override
  String get gameBlock => '차단';

  @override
  String get gameUnblocked => '차단이 해제되었습니다';

  @override
  String get gameBlocked => '차단되었습니다';

  @override
  String get gameReport => '신고';

  @override
  String get gameClose => '닫기';

  @override
  String get gameProfileNotFound => '프로필을 찾을 수 없습니다';

  @override
  String get gameTichuSeasonRanked => '티츄 시즌 랭킹전';

  @override
  String get gameStatRecord => '전적';

  @override
  String get gameStatWinRate => '승률';

  @override
  String get gameOverallRecord => '전체 전적';

  @override
  String gameRecordFormat(int games, int wins, int losses) {
    return '$games전 $wins승 $losses패';
  }

  @override
  String get gameMannerGood => '좋음';

  @override
  String get gameMannerNormal => '보통';

  @override
  String get gameMannerBad => '나쁨';

  @override
  String get gameMannerVeryBad => '아주 나쁨';

  @override
  String get gameMannerWorst => '최악';

  @override
  String gameManner(String label) {
    return '매너 $label';
  }

  @override
  String get gameDesertionLabel => '탈주';

  @override
  String gameDesertions(int count) {
    return '탈주 $count';
  }

  @override
  String get gameRecentMatchesTitle => '최근 전적';

  @override
  String gameRecentMatchesDesc(int count) {
    return '최근 $count경기 결과를 확인할 수 있습니다.';
  }

  @override
  String get gameRecentMatchesThree => '최근 전적 (3)';

  @override
  String get gameSeeMore => '더보기';

  @override
  String get gameNoRecentMatches => '최근 전적이 없습니다';

  @override
  String get gameMatchDesertion => '탈';

  @override
  String get gameMatchDraw => '무';

  @override
  String get gameMatchWin => '승';

  @override
  String get gameMatchLoss => '패';

  @override
  String get gameMatchTypeRanked => '랭크';

  @override
  String get gameMatchTypeNormal => '일반';

  @override
  String get gameViewProfile => '프로필 보기';

  @override
  String get gameCancel => '취소';

  @override
  String get gameReportReasonAbuse => '욕설/비방';

  @override
  String get gameReportReasonSpam => '도배/스팸';

  @override
  String get gameReportReasonNickname => '부적절한 닉네임';

  @override
  String get gameReportReasonGameplay => '게임 방해';

  @override
  String get gameReportReasonOther => '기타';

  @override
  String gameReportTitle(String nickname) {
    return '$nickname 신고';
  }

  @override
  String get gameReportWarning => '신고는 운영팀이 확인합니다.\n허위 신고는 제재될 수 있어요.';

  @override
  String get gameSelectReason => '사유 선택';

  @override
  String get gameReportDetailHint => '상세 사유를 입력해주세요 (선택)';

  @override
  String get gameReportSubmit => '신고하기';

  @override
  String get gameLeaveTitle => '게임 나가기';

  @override
  String get gameLeaveConfirm => '정말 게임을 나가시겠습니까?\n게임 중 나가면 팀에 피해가 됩니다.';

  @override
  String get gameLeave => '나가기';

  @override
  String get gameCallError => '콜된 숫자를 먼저 내야 합니다!';

  @override
  String gameTimeout(String playerName) {
    return '$playerName 시간 초과!';
  }

  @override
  String gameDesertionTimeout(String playerName) {
    return '$playerName 탈주! (시간 초과 3회)';
  }

  @override
  String gameDesertionLeave(String playerName) {
    return '$playerName 님이 게임을 떠났습니다';
  }

  @override
  String get gameSpectator => '관전자';

  @override
  String gameCardViewRequest(String nickname) {
    return '$nickname님이 패 보기를 요청했습니다';
  }

  @override
  String get gameReject => '거부';

  @override
  String get gameAllow => '허가';

  @override
  String get gameAlwaysReject => '항상 거절';

  @override
  String get gameAlwaysAllow => '항상 승인';

  @override
  String get gameCardViewPolicyTitle => '패 보기 요청 정책';

  @override
  String get gameCardViewPolicyAsk => '매번 확인';

  @override
  String get gameCardViewPolicyAllow => '항상 허용';

  @override
  String get gameCardViewPolicyDeny => '항상 거부';

  @override
  String get settingsCardViewPolicy => '패 보기 요청 정책';

  @override
  String get settingsCardViewPolicyDescription =>
      '관전자가 내 패를 볼 수 있게 할지 정책을 설정합니다. 게임을 바꿔도 유지됩니다.';

  @override
  String get gameSpectatorList => '관전자 목록';

  @override
  String get gameNoSpectators => '관전 중인 사람이 없습니다';

  @override
  String get gameViewingMyCards => '내 패를 보는 중';

  @override
  String get gameNoViewers => '보고 있는 사람 없음';

  @override
  String get gamePartner => '파트너';

  @override
  String get gameLeftPlayer => '좌측';

  @override
  String get gameRightPlayer => '우측';

  @override
  String get gameMyTurn => '내 턴!';

  @override
  String gamePlayerTurn(String name) {
    return '$name의 턴';
  }

  @override
  String gameCall(String rank) {
    return '콜 $rank';
  }

  @override
  String get gameMyTurnShort => '내 턴';

  @override
  String gamePlayerTurnShort(String name) {
    return '$name 턴';
  }

  @override
  String gamePlayerWaiting(String name) {
    return '$name 대기';
  }

  @override
  String gameTimerLabel(String turnLabel, int seconds) {
    return '$turnLabel $seconds초';
  }

  @override
  String get gameScoreHistory => '점수 기록';

  @override
  String get gameScoreHistorySubtitle => '라운드별 점수 변화와 현재 합계';

  @override
  String get gameNoCompletedRounds => '아직 완료된 라운드가 없습니다';

  @override
  String gameTeamLabel(String label) {
    return '팀 $label';
  }

  @override
  String gameDogPlayedBy(String name) {
    return '$name이(가) 개를 냈어';
  }

  @override
  String get gameDogPlayed => '개가 나왔어';

  @override
  String gameDogPassedTo(String from, String to) {
    return '$from이(가) 개를 냈어 → $to 선공';
  }

  @override
  String get gamePlayedCards => '가 낸 패';

  @override
  String get gamePlay => '내기';

  @override
  String get gamePass => '패스';

  @override
  String get gameLargeTichuQuestion => '라지 티츄?';

  @override
  String get gameDeclare => '선언!';

  @override
  String get gameSmallTichuDeclare => '스몰 티츄 선언';

  @override
  String get gameSmallTichuConfirmTitle => '스몰 티츄 선언';

  @override
  String get gameSmallTichuConfirmContent =>
      '스몰 티츄를 선언하시겠습니까?\n성공 시 +100점, 실패 시 -100점';

  @override
  String get gameDeclareButton => '선언';

  @override
  String get gameSelectRecipient => '카드를 줄 상대 선택';

  @override
  String gameSelectExchangeCard(int count) {
    return '교환할 카드 선택 ($count/3)';
  }

  @override
  String get gameReset => '초기화';

  @override
  String get gameExchangeComplete => '교환 완료';

  @override
  String get gameDragonQuestion => '용 트릭을 누구에게 주시겠습니까?';

  @override
  String get gameSelectCallRank => '콜할 숫자를 선택하세요';

  @override
  String get gameGameEnd => '게임 종료!';

  @override
  String get gameRoundEnd => '라운드 종료!';

  @override
  String get gameMyTeamWin => '우리 팀 승리!';

  @override
  String get gameEnemyTeamWin => '상대 팀 승리!';

  @override
  String get gameDraw => '무승부!';

  @override
  String get gameThisRound => '이번 라운드: ';

  @override
  String get gameTotalScore => '총점: ';

  @override
  String get gameScoreUs => '우리';

  @override
  String get gameScoreThem => '상대';

  @override
  String get gameAutoReturnLobby => '3초 후 대기실로 돌아갑니다';

  @override
  String get gameAutoNextRound => '3초 후 자동 진행...';

  @override
  String gameRankedScore(int score) {
    return '랭크전 점수 $score';
  }

  @override
  String get gameRankDiamond => '다이아';

  @override
  String get gameRankGold => '골드';

  @override
  String get gameRankSilver => '실버';

  @override
  String get gameRankBronze => '브론즈';

  @override
  String gameFinishPosition(int position) {
    return '$position등!';
  }

  @override
  String gameCardCount(int count) {
    return '$count장';
  }

  @override
  String get gamePhaseLargeTichu => '라지 티츄 선언';

  @override
  String get gamePhaseDealing => '카드 분배 중';

  @override
  String get gamePhaseExchange => '카드 교환';

  @override
  String get gamePhasePlaying => '게임 진행 중';

  @override
  String get gamePhaseRoundEnd => '라운드 종료';

  @override
  String get gamePhaseGameEnd => '게임 종료';

  @override
  String get gameReceivedCards => '받은 카드';

  @override
  String get gameBadgeLarge => '라지';

  @override
  String get gameBadgeSmall => '스몰';

  @override
  String get gameFxSmallTichu => '스몰 티츄!';

  @override
  String get gameFxLargeTichu => '라지 티츄!';

  @override
  String get gameFxSmallTichuSuccess => '스몰 티츄 성공!';

  @override
  String get gameFxLargeTichuSuccess => '라지 티츄 성공!';

  @override
  String get gameFxSmallTichuFail => '스몰 티츄 실패';

  @override
  String get gameFxLargeTichuFail => '라지 티츄 실패';

  @override
  String get gameFxOneTwo => '원투 피니시!';

  @override
  String gameFxFinished(String name, int rank) {
    return '$name $rank등!';
  }

  @override
  String gameFinishRank(int rank) {
    return '$rank등';
  }

  @override
  String get gameNotAfk => '잠수 아님';

  @override
  String get spectatorRecovering => '관전 복구 중...';

  @override
  String get spectatorTransitioning => '관전 화면 전환 중...';

  @override
  String get spectatorRecheckingState => '현재 관전 상태를 다시 확인하고 있습니다.';

  @override
  String get spectatorWatching => '관전 중';

  @override
  String get spectatorWaitingForGame => '게임 시작 대기 중...';

  @override
  String get spectatorSit => '착석';

  @override
  String get spectatorHost => '방장';

  @override
  String get spectatorReady => '준비 완료';

  @override
  String get spectatorWaiting => '대기 중';

  @override
  String get spectatorBlueTeamWin => 'A팀 승리!';

  @override
  String get spectatorRedTeamWin => 'B팀 승리!';

  @override
  String spectatorTeamWin(String team) {
    return 'Team $team 승리!';
  }

  @override
  String get spectatorDraw => '무승부!';

  @override
  String spectatorTeamScores(int scoreA, int scoreB) {
    return 'Team A: $scoreA | Team B: $scoreB';
  }

  @override
  String get spectatorAutoReturn => '3초 후 대기실로 돌아갑니다';

  @override
  String get spectatorPhaseLargeTichu => '라지 티츄';

  @override
  String get spectatorPhaseCardExchange => '카드 교환';

  @override
  String get spectatorPhasePlaying => '플레이 중';

  @override
  String get spectatorPhaseRoundEnd => '라운드 종료';

  @override
  String get spectatorPhaseGameEnd => '게임 종료';

  @override
  String get spectatorFinished => '완료';

  @override
  String spectatorRequesting(int count) {
    return '요청 중... ($count장)';
  }

  @override
  String spectatorRequestCardView(int count) {
    return '패 보기 요청 ($count장)';
  }

  @override
  String get spectatorSoundEffects => '효과음';

  @override
  String get spectatorListTitle => '관전자 목록';

  @override
  String get spectatorNoSpectators => '관전자가 없습니다';

  @override
  String get spectatorClose => '닫기';

  @override
  String get spectatorChat => '채팅';

  @override
  String get spectatorMessageHint => '메시지 입력...';

  @override
  String get spectatorNewTrick => '새 판 시작';

  @override
  String spectatorPlayedCards(String name) {
    return '$name이(가) 낸 패';
  }

  @override
  String get rulesTitle => '게임 설명';

  @override
  String get rulesTabTichu => '티츄';

  @override
  String get rulesTabSkullKing => '스컬킹';

  @override
  String get rulesTabLoveLetter => '러브레터';

  @override
  String get rulesTichuGoalTitle => '게임 목표';

  @override
  String get rulesTichuGoalBody =>
      '4인 2팀(마주 본 두 사람이 한 팀)으로 진행하는 트릭테이킹 게임입니다. 상대팀보다 먼저 목표 점수에 도달하면 승리합니다.';

  @override
  String get rulesTichuCardCompositionTitle => '카드 구성 (총 56장)';

  @override
  String get rulesTichuNumberCards => '숫자 카드 (2 ~ A)';

  @override
  String get rulesTichuNumberCardsSub => '4 문양 × 13장';

  @override
  String get rulesTichuMahjong => '참새 (Mahjong)';

  @override
  String get rulesTichuMahjongSub => '게임을 시작하는 카드';

  @override
  String get rulesTichuDog => '개 (Dog)';

  @override
  String get rulesTichuDogSub => '리드권을 파트너에게 넘김';

  @override
  String get rulesTichuPhoenix => '불사조 (Phoenix)';

  @override
  String get rulesTichuPhoenixSub => '만능 카드 (-25점)';

  @override
  String get rulesTichuDragon => '용 (Dragon)';

  @override
  String get rulesTichuDragonSub => '가장 강한 카드 (+25점)';

  @override
  String get rulesTichuSpecialTitle => '특수 카드 규칙';

  @override
  String get rulesTichuSpecialMahjongTitle => '참새 (Mahjong)';

  @override
  String get rulesTichuSpecialMahjongLine1 => '이 카드를 가진 사람이 가장 먼저 게임을 시작합니다.';

  @override
  String get rulesTichuSpecialMahjongLine2 =>
      '참새 카드를 낼 때 원하는 숫자(2~14)를 선언할 수 있고, 다음 플레이어는 선언된 숫자를 포함한 조합을 반드시 내야 합니다. (해당 숫자를 가지고 있지 않으면 무시 가능)';

  @override
  String get rulesTichuSpecialDogTitle => '개 (Dog)';

  @override
  String get rulesTichuSpecialDogLine1 => '리드할 때만 낼 수 있으며, 즉시 리드권을 파트너에게 넘깁니다.';

  @override
  String get rulesTichuSpecialDogLine2 => '점수 계산에서는 0점입니다.';

  @override
  String get rulesTichuSpecialPhoenixTitle => '불사조 (Phoenix)';

  @override
  String get rulesTichuSpecialPhoenixLine1 =>
      '싱글로 낼 때는 앞에 낸 카드의 숫자 + 0.5로 취급됩니다. 단, 용 위에는 낼 수 없습니다.';

  @override
  String get rulesTichuSpecialPhoenixLine2 =>
      '조합(페어/트리플/풀하우스/스트레이트 등) 안에서 사용할 때는 어떤 숫자로도 대체할 수 있습니다.';

  @override
  String get rulesTichuSpecialPhoenixLine3 => '획득 시 -25점이므로 먹으면 손해입니다.';

  @override
  String get rulesTichuSpecialDragonTitle => '용 (Dragon)';

  @override
  String get rulesTichuSpecialDragonLine1 => '가장 강한 카드이며, 싱글로만 낼 수 있습니다.';

  @override
  String get rulesTichuSpecialDragonLine2 =>
      '획득 시 +25점이지만, 용으로 이긴 트릭은 상대팀 중 한 명에게 넘겨줘야 합니다.';

  @override
  String get rulesTichuDeclarationTitle => '티츄 선언';

  @override
  String get rulesTichuDeclarationBody =>
      '티츄는 \"이번 라운드에서 내가 1등으로 손패를 다 털겠다\"는 선언입니다. 성공하면 팀 점수가 올라가고 실패하면 감점됩니다.';

  @override
  String get rulesTichuLargeTichu => '라지 티츄';

  @override
  String get rulesTichuLargeTichuWhen => '처음 8장만 받았을 때 (나머지 6장을 보기 전) 선언';

  @override
  String get rulesTichuSmallTichu => '스몰 티츄';

  @override
  String get rulesTichuSmallTichuWhen => '14장을 모두 받은 후, 첫 카드를 한 장도 내기 전에 선언';

  @override
  String rulesTichuDeclSuccess(String points) {
    return '성공 $points';
  }

  @override
  String rulesTichuDeclFail(String points) {
    return '실패 $points';
  }

  @override
  String get rulesTichuFlowTitle => '진행 순서';

  @override
  String get rulesTichuFlowBody =>
      '1. 모든 플레이어가 먼저 8장씩 카드를 받습니다.\n2. 8장을 보고 원하면 라지 티츄를 선언할 수 있습니다.\n3. 나머지 6장을 받아 총 14장이 됩니다.\n4. 나를 제외한 3명의 플레이어에게 카드를 1장씩 교환(패스)합니다.\n5. 교환 후 카드를 한 장도 내기 전에 원하면 스몰 티츄를 선언할 수 있습니다.\n6. 참새(Mahjong)를 가진 사람이 먼저 카드를 내며 첫 리드를 시작합니다.';

  @override
  String get rulesTichuPlayTitle => '플레이 규칙';

  @override
  String get rulesTichuPlayBody =>
      '• 선 플레이어가 낸 조합과 같은 형태의 조합만 그 위에 낼 수 있습니다. (예: 싱글 위에는 더 높은 싱글, 페어 위에는 더 높은 페어)\n• 사용 가능한 조합:\n   - 싱글 (카드 1장)\n   - 페어 (같은 숫자 2장)\n   - 트리플 (같은 숫자 3장)\n   - 풀하우스 (트리플 + 페어)\n   - 스트레이트 (연속된 숫자 5장 이상)\n   - 연속 페어 (연속된 페어 2쌍 이상 = 4장 이상)\n• 본인 차례에 낼 카드가 없거나 내기 싫으면 패스할 수 있습니다.';

  @override
  String get rulesTichuBombTitle => '폭탄';

  @override
  String get rulesTichuBombBody =>
      '폭탄은 자신의 차례가 아니더라도 언제든 낼 수 있으며, 어떤 조합도 이길 수 있는 특수 조합입니다.\n\n• 포카드 폭탄: 같은 숫자 4장 (예: 7♠ 7♥ 7♦ 7♣)\n• 스트레이트 플러시 폭탄: 같은 문양으로 연속된 5장 이상\n\n폭탄끼리의 우열:\n  스트레이트 플러시 > 포카드\n  같은 종류끼리는 더 높은 숫자/더 긴 스트레이트가 우세';

  @override
  String get rulesTichuScoringTitle => '점수 계산';

  @override
  String get rulesTichuScoringBody =>
      '카드 점수:\n• 5: 5점\n• 10, K: 10점\n• 용: +25점 / 불사조: -25점\n• 나머지 카드: 0점\n\n라운드 정산:\n• 1등으로 손패를 다 턴 사람은 꼴찌(4등)가 그동안 먹은 트릭 점수를 모두 가져갑니다.\n• 꼴찌의 손에 남아있는 카드는 상대팀의 점수로 들어갑니다.\n• 마주 본 한 팀이 1등·2등으로 먼저 나가면 \"원더(Double Victory)\" — 해당 라운드 즉시 종료, 이긴 팀 +200점 (트릭 점수 계산 없음).\n• 티츄 선언 성공/실패 보너스가 여기에 더해집니다.';

  @override
  String get rulesTichuWinTitle => '승리 조건';

  @override
  String get rulesTichuWinBody =>
      '방 생성 시 설정한 목표 점수(기본 1000점)에 먼저 도달한 팀이 승리합니다. 랭크전은 1000점 고정입니다.';

  @override
  String get rulesSkGoalTitle => '게임 목표';

  @override
  String get rulesSkGoalBody =>
      '2~6명이 개인전으로 진행하는 트릭테이킹 게임입니다. 총 10 라운드 동안 매 라운드마다 자신이 이길 트릭 수를 정확히 예측해야 점수를 얻습니다.';

  @override
  String get rulesSkCardCompositionTitle => '카드 구성 (기본 총 66장)';

  @override
  String get rulesSkNumberCards => '숫자 카드 (1 ~ 13)';

  @override
  String get rulesSkNumberCardsSub => '4 문양 × 13장 (노랑 / 초록 / 보라 / 검정)';

  @override
  String get rulesSkEscape => '도주 (Escape)';

  @override
  String get rulesSkEscapeSub => '트릭을 이기지 않음';

  @override
  String get rulesSkPirate => '해적 (Pirate)';

  @override
  String get rulesSkPirateSub => '숫자 카드를 모두 이김';

  @override
  String get rulesSkMermaid => '인어 (Mermaid)';

  @override
  String get rulesSkMermaidSub => '스컬킹을 포획 (+50 보너스)';

  @override
  String get rulesSkSkullKing => '스컬킹 (Skull King)';

  @override
  String get rulesSkSkullKingSub => '해적을 이김 (해적당 +30 보너스)';

  @override
  String get rulesSkTigress => '티그리스 (Tigress)';

  @override
  String get rulesSkTigressSub => '해적 또는 도주 중 선택하여 사용';

  @override
  String get rulesSkIncludedByDefault => '기본 포함';

  @override
  String rulesSkCardCount(int count) {
    return '$count장';
  }

  @override
  String get rulesSkTrumpTitle => '검정 문양 = 트럼프';

  @override
  String get rulesSkTrumpBody =>
      '검정 숫자 카드는 다른 문양의 숫자 카드를 숫자에 상관없이 모두 이깁니다. 단, 리드 수트를 따라 낼 수 있다면 반드시 따라야 하고, 해당 문양이 없을 때만 검정을 낼 수 있습니다.\n\n리드 수트는 트릭에서 가장 먼저 나온 숫자 카드의 문양입니다. 도주·보물이 먼저 나왔다면 그 다음에 나온 숫자 카드가 리드 수트를 정합니다. 반면 해적·인어·스컬킹·크라켄·흰고래가 숫자 카드보다 먼저 나오면 그 트릭에는 리드 수트가 없으며, 이후 낸 숫자 카드도 리드 수트가 되지 않아 자유롭게 카드를 낼 수 있습니다.';

  @override
  String get rulesSkSpecialTitle => '특수 카드 규칙';

  @override
  String get rulesSkSpecialEscapeTitle => '도주 (Escape)';

  @override
  String get rulesSkSpecialEscapeLine1 =>
      '절대 트릭을 이기지 않습니다. 수트 팔로잉에 상관없이 언제든 낼 수 있으며, 도주를 먼저 내도 리드 수트는 정해지지 않고 다음에 나오는 숫자 카드가 리드 수트를 정합니다.';

  @override
  String get rulesSkSpecialEscapeLine2 =>
      '모든 플레이어가 도주만 낸 경우에는 가장 먼저 낸 플레이어(리드 플레이어)가 트릭을 가져갑니다.';

  @override
  String get rulesSkSpecialPirateTitle => '해적 (Pirate)';

  @override
  String get rulesSkSpecialPirateLine1 =>
      '모든 숫자 카드(검정 트럼프 포함)를 이깁니다. 같은 트릭에 여러 해적이 나오면 먼저 낸 해적이 이깁니다.';

  @override
  String get rulesSkSpecialPirateLine2 => '인어에게 이기지만 스컬킹에게는 패배합니다.';

  @override
  String get rulesSkSpecialMermaidTitle => '인어 (Mermaid)';

  @override
  String get rulesSkSpecialMermaidLine1 => '해적에게는 패배하지만, 스컬킹을 포획하여 이깁니다.';

  @override
  String get rulesSkSpecialMermaidLine2 => '인어가 스컬킹을 잡으면 해당 트릭 승자에게 +50 보너스.';

  @override
  String get rulesSkSpecialMermaidLine3 => '인어만 나온 경우 숫자 카드를 이깁니다.';

  @override
  String get rulesSkSpecialSkullKingTitle => '스컬킹 (Skull King)';

  @override
  String get rulesSkSpecialSkullKingLine1 => '해적을 이기며, 해적 1명당 +30 보너스를 얻습니다.';

  @override
  String get rulesSkSpecialSkullKingLine2 => '단, 인어에게는 포획당해 패배합니다.';

  @override
  String get rulesSkSpecialTigressTitle => '티그리스 (Tigress) — 기본 1장';

  @override
  String get rulesSkSpecialTigressLine1 => '카드를 낼 때 해적 또는 도주 중 하나를 선택합니다.';

  @override
  String get rulesSkSpecialTigressLine2 =>
      '해적으로 낸 티그리스는 해적과 동일하게 작동하며 스컬킹에게 +30 보너스도 포함됩니다.';

  @override
  String get rulesSkSpecialTigressLine3 =>
      '도주로 낸 티그리스는 도주와 동일하게 작동하며 트릭을 이기지 않습니다.';

  @override
  String get rulesSkSpecialTigressLine4 =>
      '해적/도주로 낸 티그리스는 카드 좌상단에 보라색 체크 마크가 표시되어 일반 해적/도주 카드와 구분됩니다.';

  @override
  String get rulesSkTigressPreviewTitle => '게임 중 표시 예시';

  @override
  String get rulesSkTigressChoiceEscape => '도주 선택';

  @override
  String get rulesSkTigressChoicePirate => '해적 선택';

  @override
  String get rulesSkFlowTitle => '진행 순서';

  @override
  String get rulesSkFlowBody =>
      '1. 라운드 N에서 각자 N장씩 카드를 받습니다. (1~10 라운드)\n2. 모든 플레이어가 동시에 자신이 이길 트릭 수를 예측(비드)합니다.\n3. 선 플레이어부터 카드를 내고, 수트 팔로잉 규칙에 따라 트릭을 진행합니다.\n4. 한 라운드가 끝나면 비드 성공/실패에 따라 점수를 계산합니다.';

  @override
  String get rulesSkScoringTitle => '점수 계산';

  @override
  String get rulesSkScoringBody =>
      '• 비드 0 성공 (트릭 0승): +10 × 라운드 번호\n• 비드 0 실패: -10 × 라운드 번호\n• 비드 N 성공 (정확히 N승): +20 × N + 보너스\n• 비드 N 실패: -10 × |차이| (보너스 없음)\n• 보너스는 비드를 정확히 맞혔을 때만 지급됩니다.';

  @override
  String get rulesSkExample1Title => '예시 1. 단순 비드 성공';

  @override
  String get rulesSkExample1Setup => '3라운드 · 비드 2 · 트릭 2승 · 보너스 없음';

  @override
  String get rulesSkExample1Calc => '20 × 2 = 40';

  @override
  String get rulesSkExample1Result => '+40점';

  @override
  String get rulesSkExample2Title => '예시 2. 비드 0 성공';

  @override
  String get rulesSkExample2Setup => '5라운드 · 비드 0 · 트릭 0승';

  @override
  String get rulesSkExample2Calc => '10 × 5 = 50';

  @override
  String get rulesSkExample2Result => '+50점';

  @override
  String get rulesSkExample3Title => '예시 3. 비드 실패';

  @override
  String get rulesSkExample3Setup => '5라운드 · 비드 3 · 트릭 1승 (차이 2)';

  @override
  String get rulesSkExample3Calc => '-10 × 2 = -20';

  @override
  String get rulesSkExample3Result => '-20점';

  @override
  String get rulesSkExample4Title => '예시 4. 스컬킹으로 해적 2명 포획';

  @override
  String get rulesSkExample4Setup => '3라운드 · 비드 2 · 트릭 2승 · 보너스 +60 (해적 2×30)';

  @override
  String get rulesSkExample4Calc => '(20 × 2) + 60 = 100';

  @override
  String get rulesSkExample4Result => '+100점';

  @override
  String get rulesSkExample5Title => '예시 5. 인어로 스컬킹 포획';

  @override
  String get rulesSkExample5Setup => '4라운드 · 비드 1 · 트릭 1승 · 보너스 +50 (인어×SK)';

  @override
  String get rulesSkExample5Calc => '(20 × 1) + 50 = 70';

  @override
  String get rulesSkExample5Result => '+70점';

  @override
  String get rulesSkExample6Title => '예시 6. 비드 0 실패 (트릭 먹힘)';

  @override
  String get rulesSkExample6Setup => '7라운드 · 비드 0 · 트릭 1승';

  @override
  String get rulesSkExample6Calc => '-10 × 7 = -70';

  @override
  String get rulesSkExample6Result => '-70점';

  @override
  String get rulesSkWinTitle => '승리 조건';

  @override
  String get rulesSkWinBody => '10 라운드가 모두 끝난 후 누적 점수가 가장 높은 플레이어가 승리합니다.';

  @override
  String get rulesSkExpansionTitle => '확장팩 (선택)';

  @override
  String get skGameIncludedExpansions => '포함된 확장팩';

  @override
  String get rulesSkExpansionBody =>
      '방 생성 시 각 확장팩을 개별적으로 선택할 수 있습니다. 확장팩 카드는 기본 덱에 추가로 섞입니다.';

  @override
  String get rulesSkExpKraken => '🐙 크라켄';

  @override
  String get rulesSkExpKrakenDesc =>
      '크라켄이 포함된 트릭은 무효가 됩니다. 아무도 트릭을 얻지 못하고 보너스도 지급되지 않습니다. 크라켄이 없었다면 이겼을 플레이어가 다음 트릭을 리드합니다.';

  @override
  String get rulesSkExpCreatureOrder =>
      '둘이 한 트릭에 같이 나오면 나중에 낸 쪽의 효과만 적용되고, 먼저 낸 쪽은 도주 카드처럼 취급합니다. 크라켄 → 흰고래 순이면 흰고래가, 흰고래 → 크라켄 순이면 크라켄이 적용됩니다.';

  @override
  String get rulesSkExpWhiteWhale => '🐋 흰고래';

  @override
  String get rulesSkExpWhiteWhaleDesc =>
      '모든 특수 카드의 효과를 무력화합니다. 트릭에서는 오직 숫자 카드만 비교하며, 수트와 무관하게 가장 높은 숫자가 승리합니다. 숫자 카드가 없는 경우 트릭이 무효가 됩니다.';

  @override
  String get rulesSkExpLoot => '💰 보물';

  @override
  String get rulesSkExpLootDesc =>
      '보물을 낸 플레이어와 그 트릭을 이긴 플레이어가 동맹이 됩니다. 라운드가 끝났을 때 동맹을 맺은 두 플레이어 모두 비드에 성공해야, 보물 1장당 각자 +20 보너스를 얻습니다. 한 명이라도 비드에 실패하면 둘 다 얻지 못합니다.';

  @override
  String get rulesLlGoalTitle => '게임 목표';

  @override
  String get rulesLlGoalBody =>
      '2~4명이 플레이하는 카드 게임입니다. 매 라운드 마지막까지 살아남거나, 덱이 떨어졌을 때 가장 높은 카드를 가진 플레이어가 토큰을 획득합니다. 먼저 일정 수의 토큰을 모으면 승리합니다.';

  @override
  String get rulesLlCardCompositionTitle => '카드 구성 (총 16장)';

  @override
  String get rulesLlGuard => '가드 (Guard)';

  @override
  String get rulesLlGuardSub => '상대의 카드를 추측하여 탈락시킴';

  @override
  String get rulesLlSpy => '사제 (Priest)';

  @override
  String get rulesLlSpySub => '상대의 카드를 몰래 확인';

  @override
  String get rulesLlBaron => '남작 (Baron)';

  @override
  String get rulesLlBaronSub => '상대와 카드 비교, 낮은 쪽 탈락';

  @override
  String get rulesLlHandmaid => '시녀 (Handmaid)';

  @override
  String get rulesLlHandmaidSub => '다음 턴까지 효과 보호';

  @override
  String get rulesLlPrince => '왕자 (Prince)';

  @override
  String get rulesLlPrinceSub => '상대의 카드를 강제로 버리게 함';

  @override
  String get rulesLlKing => '왕 (King)';

  @override
  String get rulesLlKingSub => '상대와 카드 교환';

  @override
  String get rulesLlCountess => '백작부인 (Countess)';

  @override
  String get rulesLlCountessSub => '왕/왕자 보유 시 반드시 사용';

  @override
  String get rulesLlPrincess => '공주 (Princess)';

  @override
  String get rulesLlPrincessSub => '내면 즉시 탈락';

  @override
  String get rulesLlCardEffectsTitle => '카드 효과 상세';

  @override
  String get rulesLlEffectGuardTitle => '가드 (1)';

  @override
  String get rulesLlEffectGuardLine1 => '다른 플레이어를 지목하고 가드를 제외한 카드 이름을 추측합니다.';

  @override
  String get rulesLlEffectGuardLine2 => '정확히 맞히면 해당 플레이어는 탈락합니다.';

  @override
  String get rulesLlEffectSpyTitle => '사제 (2)';

  @override
  String get rulesLlEffectSpyLine1 => '다른 플레이어를 지목하고 그 플레이어의 손 카드를 비공개로 확인합니다.';

  @override
  String get rulesLlEffectBaronTitle => '남작 (3)';

  @override
  String get rulesLlEffectBaronLine1 => '다른 플레이어를 지목하고 서로 카드를 비교합니다.';

  @override
  String get rulesLlEffectBaronLine2 =>
      '카드 숫자가 낮은 쪽이 탈락합니다. 동점이면 아무 일도 일어나지 않습니다.';

  @override
  String get rulesLlEffectHandmaidTitle => '시녀 (4)';

  @override
  String get rulesLlEffectHandmaidLine1 =>
      '다음 자신의 턴이 올 때까지 다른 플레이어의 카드 효과 대상이 될 수 없습니다.';

  @override
  String get rulesLlEffectPrinceTitle => '왕자 (5)';

  @override
  String get rulesLlEffectPrinceLine1 =>
      '아무 플레이어(자신 포함)를 지목하여 손 카드를 버리게 한 뒤 새 카드를 뽑게 합니다.';

  @override
  String get rulesLlEffectPrinceLine2 => '공주를 버리게 되면 해당 플레이어는 탈락합니다.';

  @override
  String get rulesLlEffectKingTitle => '왕 (6)';

  @override
  String get rulesLlEffectKingLine1 => '다른 플레이어를 지목하고 서로 손 카드를 교환합니다.';

  @override
  String get rulesLlEffectCountessTitle => '백작부인 (7)';

  @override
  String get rulesLlEffectCountessLine1 =>
      '손에 왕(6) 또는 왕자(5)와 함께 들고 있다면 반드시 백작부인을 내야 합니다.';

  @override
  String get rulesLlEffectCountessLine2 =>
      '그 외의 경우 자유롭게 낼 수 있으며, 별도의 효과는 없습니다.';

  @override
  String get rulesLlEffectPrincessTitle => '공주 (8)';

  @override
  String get rulesLlEffectPrincessLine1 => '어떤 이유로든 이 카드를 내거나 버리면 즉시 탈락합니다.';

  @override
  String get rulesLlFlowTitle => '진행 순서';

  @override
  String get rulesLlFlowBody =>
      '1. 덱에서 카드 1장을 앞면이 보이지 않게 제외합니다. (2인일 때는 추가로 3장을 앞면이 보이게 제외)\n2. 각 플레이어에게 카드 1장씩 나눠줍니다.\n3. 턴이 되면 덱에서 카드 1장을 뽑아 손에 들고, 2장 중 1장을 선택하여 효과를 사용합니다.\n4. 효과를 적용한 후 다음 플레이어의 턴으로 넘어갑니다.\n5. 생존자가 1명 남거나 덱이 떨어지면 라운드가 종료됩니다.';

  @override
  String get rulesLlWinTitle => '승리 조건';

  @override
  String get rulesLlWinBody =>
      '라운드 종료 시 생존자 중 가장 높은 카드를 가진 플레이어가 토큰을 획득합니다. 동률 시 처리 순서:\n1. 그 라운드 동안 낸 카드들의 숫자 합이 더 큰 쪽이 승리.\n2. 그것도 같으면 동률인 모두가 토큰 획득.\n\n필요 토큰 수:\n• 2인: 4토큰\n• 3인: 3토큰\n• 4인: 2토큰';

  @override
  String get rulesTabMighty => '마이티';

  @override
  String get rulesMtGoalTitle => '게임 목표';

  @override
  String get rulesMtGoalBody =>
      '5명 또는 6명이 즐기는 트릭테이킹 카드 게임입니다. 한 명이 주공이 되어 프렌드를 지정하고, 둘이서 비딩한 점수 이상의 점수 카드를 모아야 합니다. 나머지 플레이어는 수비팀(야당)이 되어 이를 저지합니다.\n\n※ 6인이 모이면 자동으로 킬 마이티 규칙이 적용되며, 방장이 한 자리를 잠그면 5인 마이티로 플레이합니다.';

  @override
  String get rulesMtCardCompositionTitle => '카드 구성 (53장)';

  @override
  String get rulesMtCardCompositionBody =>
      '표준 52장 (4문양 × 13랭크: 2–A) + 조커 1장\n카드 세기 순서: A > K > Q > J > 10 > 9 > … > 2\n점수 카드: A = 1점, K = 1점, Q = 1점, J = 1점, 10 = 1점 (총 20점)\n\n[분배]\n• 5인: 각자 10장 + 키티 3장\n• 6인: 각자 8장 + 키티 5장';

  @override
  String get rulesMtSpecialTitle => '특수 카드';

  @override
  String get rulesMtSpecialMightyTitle => '마이티';

  @override
  String get rulesMtSpecialMightyLine1 =>
      '게임에서 가장 강한 카드입니다. 조커콜을 제외한 모든 카드를 이깁니다.';

  @override
  String get rulesMtSpecialMightyLine2 =>
      '기본적으로 스페이드 A입니다. 기루다(으뜸패)가 스페이드면 다이아몬드 A가 마이티가 됩니다.';

  @override
  String get rulesMtSpecialMightyAltLabel => '기루다=♠ 일 때';

  @override
  String get rulesMtSpecialJokerTitle => '조커';

  @override
  String get rulesMtSpecialJokerLine1 =>
      '두 번째로 강한 카드입니다. 조커콜이 나오지 않는 한 모든 트릭에서 승리합니다.';

  @override
  String get rulesMtSpecialJokerLine2 =>
      '조커로 리드할 때, 조커 소유자가 다른 플레이어들이 따라야 할 문양을 선언합니다.\n첫 트릭과 마지막 트릭에서는 조커의 힘이 무효화됩니다.';

  @override
  String get rulesMtSpecialJokerCallTitle => '조커콜';

  @override
  String get rulesMtSpecialJokerCallLine1 =>
      '지정된 조커콜 카드(기본 ♣3)가 트릭을 리드하면, 조커는 힘을 잃고 가장 약한 카드로 취급됩니다.';

  @override
  String get rulesMtSpecialJokerCallLine2 => '기루다가 클럽이면 조커콜은 ♠3이 됩니다.';

  @override
  String get rulesMtBiddingTitle => '비딩';

  @override
  String get rulesMtBiddingBody =>
      '플레이어들은 차례대로 비딩하며, 20점 중 몇 점을 획득할지 선언합니다.\n\n• 최소 비딩: 5인 모드 13, 6인 킬 마이티 14\n• 최대 비딩: 20\n\n가장 높은 비딩을 한 플레이어가 주공이 되어 기루다(으뜸 문양)를 선택합니다. 모든 플레이어가 패스하면 무승부로 카드를 다시 나눕니다.\n\n※ 비딩 중 손패가 약하면 딜미스를 선언해 새 라운드를 시작할 수 있습니다.';

  @override
  String get rulesMtDealMissTitle => '딜미스 (Deal Miss)';

  @override
  String get rulesMtDealMissBody =>
      '비딩 단계에서 손패가 매우 약하면 딜미스를 선언할 수 있습니다.\n\n[손패 점수 계산]\n• 스페이드 A = 0점\n• 조커 = 손패 점수 카드 중 가장 값이 큰 1장을 상쇄\n• A / K / Q / J = 각 1점\n• 10 = 0.5점\n\n[선언 조건]\n• 내 차례이며 아직 비딩이나 패스를 하지 않은 상태\n• 5인 마이티: 손패 점수 0.5점 이하\n• 6인 킬 마이티: 손패 점수 정확히 0점\n\n[효과]\n• 선언자 즉시 −5점\n• 이 5점은 \"딜미스 풀\"에 누적\n• 카드를 다시 섞어 같은 딜러가 재분배, 새 비딩 시작\n• 풀은 다음으로 성공하는 주공이 보너스로 획득 (실패 시 유지)';

  @override
  String get rulesMtKillTitle => '킬 선언 (6인 전용)';

  @override
  String get rulesMtKillBody =>
      '6명이 모이면 비딩 종료 후 주공이 \"죽일 카드\" 한 장을 지정하는 킬 단계가 추가됩니다. 자기 손패에 있는 카드는 킬할 수 없습니다.\n\n[① 킬 성공 — 지정 카드가 다른 플레이어 손에 있을 때]\n• 피킬자의 손패 8장 + 바닥 키티 5장 = 13장을 다시 섞음\n• 주공이 5장, 나머지 4명이 각 2장 수령\n• 피킬자는 이 라운드에서 제외 (점수 0점)\n• 이후 5인 마이티와 동일하게 진행 (3장 버리고 친구 지정)\n\n[② 주공 자살 — 지정 카드가 바닥 키티에 있을 때]\n• 주공의 손패 8장 + 바닥 5장 = 13장 재분배\n• 나머지 5명이 각 2장, 남은 3장은 새 키티\n• 주공은 라운드 제외 (0점)\n• 5인 마이티 비딩을 처음부터 다시 시작 (최소 13, 딜미스 0.5점)';

  @override
  String get rulesMtFriendTitle => '프렌드 선언';

  @override
  String get rulesMtFriendBody =>
      '비딩에서 이긴 후, 주공은 특정 카드를 지정하여 프렌드를 선언합니다 (예: \'스페이드 K\'). 해당 카드를 가진 플레이어가 주공의 비밀 아군이 되며, 카드가 나올 때 정체가 밝혀집니다.\n\n주공은 프렌드 없이 혼자 플레이하거나, 초구 프렌드(첫 트릭 승자)를 지정할 수도 있습니다.';

  @override
  String get rulesMtKittyTitle => '키티 교환';

  @override
  String get rulesMtKittyBody =>
      '주공은 키티 카드 3장을 받고, 손패에서 3장을 버립니다.\n\n이 단계에서 주공은 비딩을 +2씩 올릴 수 있으며 (최대 20), 기루다 문양 변경 여부는 자유입니다.';

  @override
  String get rulesMtTrickTitle => '트릭 규칙';

  @override
  String get rulesMtTrickBody =>
      '1. 리드 플레이어가 카드를 내어 리드 문양을 정합니다.\n2. 다른 플레이어는 가능하면 같은 문양을 내야 합니다.\n3. 같은 문양이 없으면 아무 카드나 낼 수 있습니다 (기루다 포함).\n4. 리드 문양 중 가장 높은 카드가 이기지만, 기루다가 나오면 가장 높은 기루다가 이깁니다.\n5. 마이티와 조커는 일반 세기 규칙을 무시합니다.\n6. 트릭 승자가 다음 트릭을 리드합니다.\n7. 첫 트릭에서는 기루다 문양으로 리드할 수 없습니다.';

  @override
  String get rulesMtScoringTitle => '점수 계산';

  @override
  String get rulesMtScoringBody =>
      '덱에 점수 카드 20장 (A, K, Q, J, 10 × 4문양 = 20장).\n\n[성공 점수]\n기본 = (비딩 − 최소비딩 + 1) × 2 + (먹은 점수 − 비딩)\n\n점수 배분:\n• 주공: 기본 × 2  (솔로는 × 4 — 프렌드 없으니 야당이 한 명 더)\n• 프렌드: 기본 × 1\n• 야당 각: −기본\n\n배율 (기본 점수에 곱셈, 주공·프렌드·야당 모두에 적용):\n• 런 (20점 올킬): ×2\n• 노기루다 (NT): ×2\n• 20비딩: ×2\n최대 배율: ×8 (런 + NT + 20비딩)\n\n[실패 점수]\n단위 = (비딩 − 먹은 점수)\n\n점수 배분:\n• 주공: −단위 × 2\n• 프렌드: −단위\n• 야당 각: +단위\n\n실패 배율:\n• 솔로 (노프렌드): 주공 −단위 × 2 × 2 = ×4 (프렌드 없으니 야당이 한 명 더)\n• 백런 (여당 10점 이하 = 야당 10점 이상): 모든 측 ×2 (비딩과 무관하게 적용)\n\n[성공 예시]\n13비딩, 프렌드 있음, 15점 획득:\n기본 = (1×2) + 2 = 4\n주공 +8, 프렌드 +4, 야당 각 −4\n\n[노프렌드 성공 예시]\n14비딩, 노프렌드, 16점 획득:\n기본 = (2×2) + 2 = 6\n주공 +24 (기본 × 4), 야당 각 −6\n(NT였다면 기본 12 → 주공 +48, 야당 각 −12)\n\n[실패 예시]\n17비딩, 프렌드 있음, 15점 획득 (2점 미달):\n단위 = 2  (백런 X)\n주공 −4, 프렌드 −2, 야당 각 +2\n\n[실패 + 백런 예시]\n17비딩, 프렌드 있음, 10점 획득 (백런):\n단위 = 7 × 2(백런) = 14\n주공 −28, 프렌드 −14, 야당 각 +14\n\n[실패 + 솔로 + 백런 예시]\n17비딩, 솔로, 5점 획득 (12점 미달, 백런):\n단위 = 12 × 2(백런) = 24\n주공 −24 × 4 = −96, 야당 각 +24';

  @override
  String get rulesMtWinTitle => '승리 조건';

  @override
  String get rulesMtWinBody =>
      '10트릭이 모두 끝나면, 주공팀이 모은 점수 카드를 셉니다.\n\n• 비딩 이상 달성 → 주공팀 승리.\n• 비딩 미달 → 수비팀 승리.\n\n여러 라운드에 걸쳐 점수를 누적하며, 세션 종료 시 가장 높은 점수의 플레이어가 최종 승리합니다.';

  @override
  String get mtPhaseBidding => '비딩';

  @override
  String get mtPhaseKitty => '키티';

  @override
  String get mtPhasePlaying => '플레이';

  @override
  String get mtPhaseRoundEnd => '라운드 종료';

  @override
  String get mtPhaseGameEnd => '게임 종료';

  @override
  String mtRoundPhase(Object round, Object phase) {
    return '라운드 $round · $phase';
  }

  @override
  String mtRoundOnly(Object round) {
    return '라운드 $round';
  }

  @override
  String get mtSolo => '노프렌드';

  @override
  String mtFriendLabel(Object label) {
    return '프렌드: $label';
  }

  @override
  String get mtChat => '채팅';

  @override
  String get mtTypeMessage => '메시지를 입력하세요...';

  @override
  String get mtLeaveGame => '게임 나가기';

  @override
  String get mtLeaveConfirm => '정말 나가시겠습니까?';

  @override
  String get mtCancel => '취소';

  @override
  String get mtLeave => '나가기';

  @override
  String get mtDeclarer => '주공';

  @override
  String get mtFriend => '프렌드';

  @override
  String mtPointCardsTitle(Object name, Object count) {
    return '$name - 점수 카드 (${count}P)';
  }

  @override
  String get mtNoPointCards => '아직 점수 카드가 없습니다';

  @override
  String get mtClose => '닫기';

  @override
  String get mtYourTurn => '내 차례';

  @override
  String get mtWaiting => '대기 중...';

  @override
  String mtPlayed(Object current, Object total) {
    return '$current/$total 플레이';
  }

  @override
  String mtFriendRevealed(Object card, Object name) {
    return '프렌드: $card → $name';
  }

  @override
  String mtFriendHidden(Object card) {
    return '프렌드: $card';
  }

  @override
  String mtWins(Object name) {
    return '$name 승리!';
  }

  @override
  String mtCurrentBid(Object points, Object suit) {
    return '현재 비딩: $points $suit';
  }

  @override
  String mtCurrentBidPoints(Object points) {
    return '현재 비딩: $points';
  }

  @override
  String mtBidPoints(Object points) {
    return '비딩 $points';
  }

  @override
  String get mtBidInProgress => '입찰 진행 중';

  @override
  String get mtPass => '패스';

  @override
  String get mtReservePass => '패스 예약';

  @override
  String get mtReservePassHint => '내 차례가 오면 자동으로 패스합니다';

  @override
  String get mtReservePassed => '예약됨';

  @override
  String get mtDealMiss => '딜미스';

  @override
  String get mtDealMissConfirmBody =>
      '딜미스를 선언하시겠습니까?\n\n본인 점수에서 5점이 차감되고, 다음에 성공하는 주공이 적립된 딜미스 점수를 모두 가져갑니다.';

  @override
  String get mtBidShort => '비딩';

  @override
  String get mtPrevTrick => '이전 트릭';

  @override
  String get profilePhotoChanged => '프로필 사진이 변경되었습니다';

  @override
  String get profilePhotoNeedItem => '프로필 사진 이용권이 필요합니다';

  @override
  String get profilePhotoUploadFailed => '사진 업로드에 실패했습니다. 다시 시도해 주세요';

  @override
  String get profilePhotoSourceTitle => '프로필 사진 변경';

  @override
  String get profilePhotoFromCamera => '카메라로 촬영';

  @override
  String get profilePhotoFromGallery => '갤러리에서 선택';

  @override
  String get profilePhotoCameraDenied => '카메라 접근이 거부되었습니다. 설정에서 권한을 허용해 주세요';

  @override
  String get profilePhotoCameraDeniedTitle => '카메라 권한이 필요합니다';

  @override
  String get profilePhotoCameraDeniedBody => '사진을 촬영하려면 설정에서 카메라 접근을 허용해 주세요.';

  @override
  String get profilePhotoOpenSettings => '설정으로 이동';

  @override
  String get profilePhotoPhotoDeniedTitle => '사진 접근 권한이 필요합니다';

  @override
  String get profilePhotoPhotoDeniedBody => '사진을 선택하려면 설정에서 사진 접근을 허용해 주세요.';

  @override
  String get profilePhotoCropTitle => '사진 자르기';

  @override
  String get profilePhotoCropHint => '손가락으로 옮기고 확대해서 원하는 부분을 맞춰 주세요';

  @override
  String get profilePhotoUploading => '프로필 사진 업로드 중입니다. 완료되면 반영됩니다';

  @override
  String get profilePhotoUploadBusy => '사진 변경이 진행 중입니다';

  @override
  String get profilePhotoRejected => '부적절한 이미지로 판단되어 등록할 수 없습니다';

  @override
  String get profilePhotoModerationDown => '이미지 검사를 할 수 없어 잠시 후 다시 시도해 주세요';

  @override
  String get mtSetting => '세팅';

  @override
  String get mtSettingConfirmTitle => '세팅 선언';

  @override
  String get mtSettingConfirmBody =>
      '남은 모든 트릭을 이길 수 있다고 선언합니다. 내 손패가 모두에게 공개되고 라운드가 종료됩니다.';

  @override
  String get mtSettingRevealTitle => '세팅 선언!';

  @override
  String mtSettingRevealBody(Object name) {
    return '$name님이 세팅을 선언했습니다. 남은 트릭은 모두 $name님이 가져갑니다.';
  }

  @override
  String get mtSettingTapToClose => '탭하면 닫힙니다';

  @override
  String get mtRaiseBidConfirmTitle => '비딩 올리기';

  @override
  String mtRaiseBidConfirmBody(Object points) {
    return '비딩을 $points(으)로 올리시겠습니까?';
  }

  @override
  String get mtChangeTrumpConfirmTitle => '기루다 변경';

  @override
  String mtChangeTrumpConfirmBody(Object points, Object suit) {
    return '기루다를 $suit(으)로 바꾸고 비딩을 $points(으)로 올리시겠습니까?';
  }

  @override
  String mtChangeTrumpNoPenaltyBody(Object suit) {
    return '기루다를 $suit(으)로 바꾸시겠습니까?';
  }

  @override
  String mtPrevTrickTitle(Object number) {
    return '$number번째 트릭';
  }

  @override
  String mtPrevTrickWinner(Object name) {
    return '승자: $name';
  }

  @override
  String mtDealMissPool(Object points) {
    return '딜미스 $points';
  }

  @override
  String mtDealMissReveal(Object name, Object score) {
    return '$name님이 $score점 패로 딜미스를 선언했습니다';
  }

  @override
  String get mtDealMissTapToClose => '화면을 탭하면 닫힙니다';

  @override
  String get mtKillPhase => '킬 선언';

  @override
  String get mtKillPhasePrompt => '죽일 카드를 선택하세요';

  @override
  String mtKillPhaseWait(Object name) {
    return '$name님이 죽일 카드를 선택 중입니다';
  }

  @override
  String mtKillResultKilled(Object declarer, Object target, Object victim) {
    return '$declarer님이 $target을(를) 지명 → $victim님 탈락';
  }

  @override
  String mtKillResultSuicide(Object declarer, Object target) {
    return '$declarer님이 $target을(를) 지명했지만 바닥 카드였습니다. 자폭!';
  }

  @override
  String get mtKillExcluded => '탈락';

  @override
  String get mtKillConfirm => '지명';

  @override
  String get mtPoints => '점수:';

  @override
  String mtBid(Object points, Object suit) {
    return '비딩 $points $suit';
  }

  @override
  String mtWaitingFor(Object name) {
    return '$name 대기 중';
  }

  @override
  String get mtExchangingKitty => '주공이 키티를 교환 중...';

  @override
  String get mtDiscard3 => '3장 버리기';

  @override
  String get mtFriendColon => '프렌드:';

  @override
  String get mtNoFriend => '노프렌드';

  @override
  String get mt1stTrick => '초구';

  @override
  String get mtJoker => '조커';

  @override
  String get mtCard => '카드';

  @override
  String get mtConfirm => '확인';

  @override
  String get mtChangeTrump => '기루다 변경';

  @override
  String get mtChangeContract => '공약 변경';

  @override
  String mtTrumpPenalty(int penalty) {
    return '비딩 +$penalty';
  }

  @override
  String mtPlayTimer(Object seconds) {
    return '내기 ($seconds초)';
  }

  @override
  String get mtPlay => '내기';

  @override
  String get mtSelectCard => '카드를 선택하세요';

  @override
  String get mtJokerSelectSuit => '조커 문양을 선택하세요';

  @override
  String get mtJokerLoses1st => '첫 트릭에서 조커가 집니다!';

  @override
  String get mtJokerLosesLast => '마지막 트릭에서 조커가 집니다!';

  @override
  String get mtJokerSuit => '조커 문양: ';

  @override
  String get mtJokerCall => '조커콜: ';

  @override
  String get mtJokerCallLabel => '조커콜';

  @override
  String get mtYes => '예';

  @override
  String get mtNo => '아니오';

  @override
  String mtRoundResult(Object round) {
    return '라운드 $round 결과';
  }

  @override
  String mtDeclarerWins(Object points) {
    return '주공 승리! (${points}P)';
  }

  @override
  String mtDeclarerFails(Object points) {
    return '주공 실패 (${points}P)';
  }

  @override
  String get mtNextRound => '다음 라운드 준비 중...';

  @override
  String get mtGameOver => '게임 종료';

  @override
  String get mtReturningToRoom => '방으로 돌아가는 중...';

  @override
  String get mtScoreHistory => '점수 기록';

  @override
  String get mtRoundAbbr => 'R';

  @override
  String get mtOpposition => '야당';

  @override
  String get mtContract => '공약';

  @override
  String mtContractWithPoints(int points) {
    return '$points공약';
  }

  @override
  String get mtLead => '리드';

  @override
  String get mtResult => '결과';

  @override
  String get mtTotal => '합계';

  @override
  String get mtSoloSuffix => '(노프렌드)';

  @override
  String get mtFriendCardJoker => '조커';

  @override
  String get mtFriendCardSolo => '노프렌드';

  @override
  String get mtFriendCard1st => '초구';

  @override
  String get mtJokerAbbr => 'JK';

  @override
  String get friendsTitle => '친구';

  @override
  String get friendsTabFriends => '친구';

  @override
  String get friendsTabSearch => '검색';

  @override
  String get friendsTabRequests => '요청';

  @override
  String get friendsEmptyList => '친구가 없어요!\n검색 탭에서 친구를 추가해보세요.';

  @override
  String friendsStatusPlayingInRoom(String roomName) {
    return '$roomName에서 게임 중';
  }

  @override
  String get friendsStatusOnline => '온라인';

  @override
  String get friendsStatusOffline => '오프라인';

  @override
  String get friendsRestrictedDuringGame => '게임 중 제한';

  @override
  String get friendsDmBlockedDuringGame => '게임 중에는 DM 채팅방에 들어갈 수 없습니다';

  @override
  String get friendsInvited => '초대됨';

  @override
  String get friendsInvite => '초대';

  @override
  String friendsInviteSent(String nickname) {
    return '$nickname님에게 초대를 보냈습니다';
  }

  @override
  String get friendsJoinRoom => '입장';

  @override
  String get friendsSpectateRoom => '관전';

  @override
  String get friendsSearchHint => '닉네임으로 검색';

  @override
  String get friendsSearchPrompt => '닉네임을 입력하여 검색하세요';

  @override
  String get friendsSearchNoResults => '검색 결과가 없습니다';

  @override
  String get friendsStatusFriend => '친구';

  @override
  String get friendsRequestReceived => '요청 받음';

  @override
  String get friendsStatusPendingShort => '요청 중';

  @override
  String get friendsStatusReceivedShort => '받음';

  @override
  String get friendsRequestSent => '요청 보냄';

  @override
  String friendsRequestSentSnackbar(String nickname) {
    return '$nickname님에게 친구 요청을 보냈습니다';
  }

  @override
  String get friendsAddFriend => '친구 추가';

  @override
  String get friendsNoRequests => '받은 요청이 없습니다';

  @override
  String friendsAccepted(String nickname) {
    return '$nickname님과 친구가 되었습니다';
  }

  @override
  String get friendsAccept => '수락';

  @override
  String get friendsReject => '거절';

  @override
  String get friendsRejected => '친구 요청을 거절했습니다';

  @override
  String get friendsReceivedSection => '받은 요청';

  @override
  String get friendsSentSection => '보낸 요청';

  @override
  String get friendsCancelRequest => '취소';

  @override
  String get friendsSentAgoJustNow => '방금 요청함';

  @override
  String friendsSentAgoMinutes(int n) {
    return '$n분 전 요청';
  }

  @override
  String friendsSentAgoHours(int n) {
    return '$n시간 전 요청';
  }

  @override
  String friendsSentAgoDays(int n) {
    return '$n일 전 요청';
  }

  @override
  String get friendsSentAgoLongAgo => '한 달 이상 전 요청';

  @override
  String get friendsDmEmpty => '메시지가 없습니다.\n첫 메시지를 보내보세요!';

  @override
  String get friendsDmInputHint => '메시지를 입력하세요';

  @override
  String get friendsRemoveTitle => '친구 삭제';

  @override
  String friendsRemoveConfirm(String nickname) {
    return '$nickname님을 친구 목록에서 삭제하시겠습니까?';
  }

  @override
  String friendsRemoved(String nickname) {
    return '$nickname님을 친구 목록에서 삭제했습니다';
  }

  @override
  String get rankingTitle => '랭킹';

  @override
  String get rankingTichu => '티츄';

  @override
  String get rankingSkullKing => '스컬킹';

  @override
  String get rankingNoData => '랭킹 데이터가 없어요';

  @override
  String rankingRecordWithWinRate(
    int total,
    int wins,
    int losses,
    int winRate,
  ) {
    return '전적 $total전 $wins승 $losses패 · 승률 $winRate%';
  }

  @override
  String get rankingSeasonScore => '시즌 점수';

  @override
  String get rankingProfileNotFound => '프로필을 찾을 수 없습니다';

  @override
  String get rankingTichuSeasonRanked => '티츄 시즌 랭킹전';

  @override
  String get rankingTichuRecord => '티츄 전적';

  @override
  String get rankingSkullKingSeasonRanked => '스컬킹 시즌 랭킹전';

  @override
  String get rankingSkullKingRecord => '스컬킹 전적';

  @override
  String get rankingMighty => '마이티';

  @override
  String get rankingMightySeasonRanked => '마이티 시즌 랭크';

  @override
  String get rankingMightyRecord => '마이티 전적';

  @override
  String rankingMightyMatchDetail(String declarer, int bid, String trump) {
    return '$declarer $bid $trump';
  }

  @override
  String get rankingLoveLetterRecord => '러브레터 전적';

  @override
  String get rankingStatRecord => '전적';

  @override
  String get rankingStatWinRate => '승률';

  @override
  String rankingRecordFormat(int games, int wins, int losses) {
    return '$games전 $wins승 $losses패';
  }

  @override
  String rankingGold(int gold) {
    return '$gold 골드';
  }

  @override
  String rankingDesertions(int count) {
    return '탈주 $count';
  }

  @override
  String get rankingRecentMatchesHeader => '최근 전적 (3)';

  @override
  String get rankingSeeMore => '더보기';

  @override
  String get rankingNoRecentMatches => '최근 전적이 없습니다';

  @override
  String get rankingBadgeDesertion => '탈';

  @override
  String get rankingBadgeDraw => '무';

  @override
  String rankingSkRankScore(String rank, int score) {
    return '$rank등 $score점';
  }

  @override
  String get rankingRecentMatchesTitle => '최근 전적';

  @override
  String get rankingMannerScore => '매너지수';

  @override
  String get shopTitle => '상점';

  @override
  String shopGoldAmount(int gold) {
    final intl.NumberFormat goldNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String goldString = goldNumberFormat.format(gold);

    return '$goldString 골드';
  }

  @override
  String get shopHowToEarn => '획득 방법';

  @override
  String get shopGoldHistory => '골드 내역';

  @override
  String shopGoldCurrent(int gold) {
    final intl.NumberFormat goldNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String goldString = goldNumberFormat.format(gold);

    return '현재 보유 골드 $goldString';
  }

  @override
  String get shopGoldHistoryDesc =>
      '게임 결과, 광고 보상, 상점 구매, 시즌 보상 내역을 최근 순으로 보여줍니다.';

  @override
  String get shopGoldHistoryEmpty => '표시할 골드 내역이 아직 없습니다.';

  @override
  String get shopGoldChangeFallback => '골드 변동';

  @override
  String get shopGoldGuideTitle => '골드 획득 방법';

  @override
  String get shopGoldGuideDesc =>
      '골드는 게임 플레이와 보상으로 얻을 수 있고, 상점에서 아이템 구매에 사용됩니다.';

  @override
  String get shopGuideNormalWin => '일반전 승리';

  @override
  String get shopGuideNormalWinValue => '+10 골드';

  @override
  String get shopGuideNormalWinDesc => '티츄와 스컬킹 일반전 승리 시 기본 보상을 받습니다.';

  @override
  String get shopGuideNormalLoss => '일반전 패배';

  @override
  String get shopGuideNormalLossValue => '+3 골드';

  @override
  String get shopGuideNormalLossDesc => '패배해도 기본 참가 보상을 받을 수 있습니다.';

  @override
  String get shopGuideRankedWin => '랭킹전 승리';

  @override
  String get shopGuideRankedWinValue => '+20 골드';

  @override
  String get shopGuideRankedWinDesc => '랭킹전은 일반전 대비 2배 골드를 지급합니다.';

  @override
  String get shopGuideRankedLoss => '랭킹전 패배';

  @override
  String get shopGuideRankedLossValue => '+6 골드';

  @override
  String get shopGuideRankedLossDesc => '랭킹전 패배 보상도 일반전 대비 2배입니다.';

  @override
  String get shopGuideAdReward => '광고 보상';

  @override
  String get shopGuideAdRewardValue => '+50 골드';

  @override
  String get shopGuideAdRewardDesc => '광고를 보면 하루에 최대 5번까지 골드를 더 받을 수 있어요.';

  @override
  String get shopGuideSeasonReward => '시즌 보상';

  @override
  String get shopGuideSeasonRewardValue => '추가 지급';

  @override
  String get shopGuideSeasonRewardDesc => '시즌 순위에 따라 시즌 종료 시 추가 골드가 지급됩니다.';

  @override
  String get shopTabShop => '상점';

  @override
  String get shopTabInventory => '인벤토리';

  @override
  String get shopNoItems => '상점 아이템이 없어요';

  @override
  String get shopCategoryBanner => '배너';

  @override
  String get shopCategoryTitle => '칭호';

  @override
  String get shopCategoryTheme => '테마';

  @override
  String get shopCategoryUtil => '유틸';

  @override
  String get shopCategoryFeature => '기능';

  @override
  String get shopCategorySeason => '시즌';

  @override
  String get shopItemEmpty => '아이템이 없어요';

  @override
  String get shopItemOwned => '보유 중';

  @override
  String get shopButtonExtend => '연장';

  @override
  String get shopButtonPurchase => '구매';

  @override
  String get shopExtendTitle => '기간 연장';

  @override
  String shopExtendConfirm(String name, int days, int price) {
    final intl.NumberFormat priceNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priceString = priceNumberFormat.format(price);

    return '이미 보유하고 있는 아이템입니다.\n$name의 기간을 $days일 연장하시겠습니까?\n\n비용: $priceString 골드';
  }

  @override
  String get shopExtendAction => '연장하기';

  @override
  String get shopUseConfirmTitle => '아이템 사용';

  @override
  String shopUseConfirmBody(String name) {
    return '$name\n\n사용하면 되돌릴 수 없습니다. 사용할까요?';
  }

  @override
  String get shopNoInventoryItems => '보유한 아이템이 없어요';

  @override
  String get shopStatusActivated => '활성화됨';

  @override
  String get shopStatusInUse => '사용 중';

  @override
  String get shopStatusReadyToUse => '사용 가능';

  @override
  String get shopPermanentOwned => '영구 보유';

  @override
  String get shopButtonUse => '사용';

  @override
  String get shopButtonEquip => '장착';

  @override
  String get shopTagSeason => '시즌 아이템';

  @override
  String get shopTagLimited => '한정판매';

  @override
  String get shopTagPermanent => '영구';

  @override
  String get shopTagConsumable => '소모품';

  @override
  String shopTagDuration(int days) {
    return '기간제 $days일';
  }

  @override
  String get shopTagDurationOnly => '기간제';

  @override
  String shopExpireDate(String date) {
    return '만료: $date';
  }

  @override
  String get shopExpireSoon => '만료 예정';

  @override
  String get shopPurchaseComplete => '구매 완료';

  @override
  String get shopExtendComplete => '기간 연장 완료';

  @override
  String shopExtendDone(String name) {
    return '$name 기간이 연장되었어요.';
  }

  @override
  String get shopPurchaseDoneConsumable => '구매가 완료되었습니다.\n인벤토리에서 사용해주세요.';

  @override
  String get shopPurchaseDonePassive => '구매가 완료되었습니다.\n구매 즉시 자동 활성화됩니다.';

  @override
  String get shopPurchaseDoneEquip => '구매가 완료되었습니다.\n바로 장착하시겠어요?';

  @override
  String get shopEquipNow => '장착하기';

  @override
  String get shopDetailCategoryBanner => '배너';

  @override
  String get shopDetailCategoryTitle => '칭호';

  @override
  String get shopDetailCategoryThemeSkin => '테마/카드 스킨';

  @override
  String get shopDetailCategoryUtility => '유틸리티';

  @override
  String get shopDetailCategoryItem => '아이템';

  @override
  String get shopDetailNormalItem => '일반 아이템';

  @override
  String get shopDetailPermanent => '영구';

  @override
  String get shopDetailConsumable => '소모품';

  @override
  String shopDetailDuration(int days) {
    return '기간제 $days일';
  }

  @override
  String get shopEffectNicknameChange => '효과: 닉네임 1회 변경';

  @override
  String shopEffectLeaveReduce(String value) {
    return '효과: 탈주 -$value';
  }

  @override
  String get shopEffectStatsReset => '효과: 전체 전적(승/패/판수) 초기화';

  @override
  String get shopEffectLeaveReset => '효과: 탈주 카운트 0으로 초기화';

  @override
  String get shopEffectSeasonStatsReset =>
      '효과: 티츄·스컬킹·마이티 랭킹 전적(승/패/판수) 모두 초기화';

  @override
  String get shopEffectTichuSeasonStatsReset => '효과: 티츄 랭킹 전적(승/패/판수) 초기화';

  @override
  String get shopEffectSKSeasonStatsReset => '효과: 스컬킹 랭킹 전적(승/패/판수) 초기화';

  @override
  String get shopEffectMightySeasonStatsReset => '효과: 마이티 랭킹 전적(승/패/판수) 초기화';

  @override
  String shopPriceGold(int price) {
    return '$price 골드';
  }

  @override
  String get shopNicknameChangeTitle => '닉네임 변경';

  @override
  String get shopNicknameChangeDesc => '새로운 닉네임을 입력해주세요.\n(2~10자, 공백 불가)';

  @override
  String get shopNicknameChangeHint => '새 닉네임';

  @override
  String get shopNicknameChangeValidation => '닉네임은 2~10자여야 합니다';

  @override
  String get shopNicknameChangeButton => '변경';

  @override
  String get shopAdCannotShow => '지금은 광고를 보여 드릴 수 없어요. 잠시 뒤에 다시 시도해 주세요';

  @override
  String shopAdWatchForGold(int current, int max) {
    return '광고 보고 50골드 받기 ($current/$max)';
  }

  @override
  String get shopAdRewardDone => '오늘의 광고 보상을 모두 받았어요';

  @override
  String get shopAdPreparing => '광고를 준비하고 있어요…';

  @override
  String get appForceUpdateTitle => '새 버전이 나왔어요!';

  @override
  String get appForceUpdateBody => '더 재밌고 안정적인 티츄를 위해\n업데이트가 꼭 필요해요. 잠깐이면 돼요!';

  @override
  String get appForceUpdateButton => '업데이트하러 가기';

  @override
  String get appEulaSubtitle => '이용약관';

  @override
  String get appEulaLoadFailed => '이용약관을 불러올 수 없습니다. 네트워크 연결을 확인해주세요.';

  @override
  String get appEulaAgree => '이용약관에 동의합니다';

  @override
  String get appEulaStart => '시작하기';

  @override
  String get serviceRestoreRefreshingSocial => '소셜 로그인 정보를 확인하는 중...';

  @override
  String get serviceRestoreSocialLogin => '소셜 계정으로 로그인하는 중...';

  @override
  String get serviceRestoreLocalLogin => '저장된 계정으로 로그인하는 중...';

  @override
  String get serviceRestoreRoomState => '방 정보를 복구하는 중...';

  @override
  String get serviceRestoreLoadingLobby => '대기실 정보를 불러오는 중...';

  @override
  String get serviceRestoreAutoLoginFailed => '자동 로그인에 실패했습니다.';

  @override
  String get serviceRestoreConnecting => '연결 중...';

  @override
  String get serviceRestoreNeedsNickname => '추가 닉네임 설정이 필요합니다.';

  @override
  String get serviceRestoreSocialFailed => '소셜 로그인 복구에 실패했습니다.';

  @override
  String get serviceRestoreSocialTokenExpired => '소셜 로그인 정보를 다시 확인해야 합니다.';

  @override
  String get serviceRestoreLocalFailed => '저장된 계정 로그인에 실패했습니다.';

  @override
  String get serviceRestoreAutoError => '자동 로그인 복구 중 오류가 발생했습니다.';

  @override
  String get serviceServerTimeout => '서버 응답 시간 초과';

  @override
  String get serviceKicked => '강퇴되었습니다';

  @override
  String get serviceRankingsLoadFailed => '랭킹을 불러오지 못했습니다';

  @override
  String get serviceGoldHistoryLoadFailed => '골드 내역을 불러오지 못했습니다';

  @override
  String get serviceAdminUsersLoadFailed => '유저 목록을 불러오지 못했습니다';

  @override
  String get serviceAdminUserDetailLoadFailed => '유저 정보를 불러오지 못했습니다';

  @override
  String get serviceAdminInquiriesLoadFailed => '문의 목록을 불러오지 못했습니다';

  @override
  String get serviceAdminReportsLoadFailed => '신고 목록을 불러오지 못했습니다';

  @override
  String get serviceAdminReportGroupLoadFailed => '신고 상세를 불러오지 못했습니다';

  @override
  String get serviceAdminActionSuccess => '처리되었습니다';

  @override
  String get serviceAdminActionFailed => '처리에 실패했습니다';

  @override
  String get serviceShopLoadFailed => '상점 정보를 불러오지 못했습니다';

  @override
  String get serviceInventoryLoadFailed => '인벤토리를 불러오지 못했습니다';

  @override
  String get serviceInquiriesLoadFailed => '문의 내역을 불러오지 못했습니다';

  @override
  String get serviceNoticesLoadFailed => '공지사항을 불러오지 못했습니다';

  @override
  String get serviceNicknameChanged => '닉네임이 변경되었습니다';

  @override
  String get serviceNicknameChangeFailed => '닉네임 변경에 실패했습니다';

  @override
  String get serviceRewardFailed => '보상을 드리지 못했어요. 잠시 뒤에 다시 시도해 주세요';

  @override
  String get serviceRoomRestoreFallback => '방 정보를 복구하지 못해 로비로 이동했습니다.';

  @override
  String get serviceInviteInGame => '게임 진행 중에는 방 초대를 보낼 수 없습니다';

  @override
  String get serviceInviteCooldown => '이미 초대를 보냈습니다. 잠시 후 다시 시도해주세요';

  @override
  String get serviceAdShowFailed => '지금은 광고를 보여 드릴 수 없어요. 잠시 뒤에 다시 시도해 주세요';

  @override
  String get serviceAdLoadFailed => '광고를 불러오지 못했어요. 잠시 뒤에 다시 시도해 주세요';

  @override
  String serviceInquiryReply(String title) {
    return '문의 답변이 도착했어요: $title';
  }

  @override
  String get serviceInquiryDefault => '문의';

  @override
  String get serviceInquiryReplyHeadline => '문의 답변이 도착했어요';

  @override
  String serviceChatBanned(String remaining) {
    return '채팅이 제한되었습니다 ($remaining 남음)';
  }

  @override
  String serviceChatBanHoursMinutes(int hours, int minutes) {
    return '$hours시간 $minutes분';
  }

  @override
  String serviceChatBanMinutes(int minutes) {
    return '$minutes분';
  }

  @override
  String serviceAdRewardSuccess(int remaining) {
    return '50골드를 받았어요! 오늘 $remaining번 더 받을 수 있어요';
  }

  @override
  String get lobbyLoveLetter => '러브레터';

  @override
  String get lobbyLoveLetterBadge => '러브레터';

  @override
  String lobbyLoveLetterPlayers(int count) {
    return '러브레터 · $count인';
  }

  @override
  String get llRound => '라운드';

  @override
  String get llPlay => '플레이';

  @override
  String get llConfirm => '확인';

  @override
  String get llOk => '확인';

  @override
  String get llRoundEnd => '라운드 종료';

  @override
  String get llRoundWinner => '라운드 승자';

  @override
  String get llRoundSharedWinners => '공동 우승';

  @override
  String get llNextRoundAuto => '잠시 후 다음 라운드가 시작됩니다...';

  @override
  String get llGameEnd => '게임 종료';

  @override
  String get llWins => '승리';

  @override
  String get llGuardSelectTarget => '가드: 대상과 카드를 선택하세요';

  @override
  String get llGuardGuessCard => '어떤 카드를 가지고 있는지 추측하세요:';

  @override
  String get llSelectTargetFor => '대상 선택:';

  @override
  String llGuardEffect(String name) {
    return '$name이(가) 가드를 사용합니다...';
  }

  @override
  String llSpyEffect(String name) {
    return '$name이(가) 사제를 사용합니다...';
  }

  @override
  String llBaronEffect(String name) {
    return '$name이(가) 남작을 사용합니다...';
  }

  @override
  String llPrinceEffect(String name) {
    return '$name이(가) 왕자를 사용합니다...';
  }

  @override
  String llKingEffect(String name) {
    return '$name이(가) 왕을 사용합니다...';
  }

  @override
  String llHandmaidEffect(String name) {
    return '$name이(가) 시녀를 사용했습니다';
  }

  @override
  String llBlockedByHandmaid(String name, String card) {
    return '$name의 $card이(가) 시녀에 막혔습니다';
  }

  @override
  String llGuardCorrect(String actor, String target) {
    return '$actor이(가) $target의 카드를 맞혔습니다! 탈락!';
  }

  @override
  String llGuardWrong(String actor, String target) {
    return '$actor이(가) $target의 카드를 틀렸습니다';
  }

  @override
  String llSpyReveal(String target) {
    return '$target의 카드:';
  }

  @override
  String llSpySawYour(String actor) {
    return '$actor이(가) 당신의 카드를 확인했습니다';
  }

  @override
  String llSpyPeeked(String actor, String target) {
    return '$actor이(가) $target의 카드를 확인했습니다';
  }

  @override
  String llBaronTie(String actor, String target) {
    return '$actor과(와) $target이(가) 동점입니다';
  }

  @override
  String llBaronLose(String loser, String winner) {
    return '$loser이(가) $winner와(과)의 남작 비교에서 탈락했습니다';
  }

  @override
  String llPrinceEliminated(String target) {
    return '$target이(가) 공주를 버려 탈락했습니다!';
  }

  @override
  String llPrinceDiscard(String target) {
    return '$target이(가) 카드를 버리고 새 카드를 뽑았습니다';
  }

  @override
  String llKingSwap(String actor, String target) {
    return '$actor과(와) $target이(가) 카드를 교환했습니다';
  }

  @override
  String get llEliminated => '탈락';

  @override
  String get llSetAsideFaceUp => '공개 제외 카드';

  @override
  String get llSetAsideHidden => '비공개 제외 카드';

  @override
  String get llPlayed => '사용한 카드:';

  @override
  String get llCardGuard => '가드';

  @override
  String get llCardSpy => '사제';

  @override
  String get llCardBaron => '남작';

  @override
  String get llCardHandmaid => '시녀';

  @override
  String get llCardPrince => '왕자';

  @override
  String get llCardKing => '왕';

  @override
  String get llCardCountess => '백작부인';

  @override
  String get llCardPrincess => '공주';

  @override
  String get llCardGuideTitle => '카드 설명';

  @override
  String get llGuardPeek => '보기';

  @override
  String llDiscardedCardsTitle(String playerName) {
    return '$playerName 사용 카드';
  }

  @override
  String get llDescGuard => '1 · 가드: 상대를 지목하고 카드를 추측합니다. 맞으면 탈락!';

  @override
  String get llDescSpy => '2 · 사제: 상대의 카드를 몰래 확인합니다.';

  @override
  String get llDescBaron => '3 · 남작: 상대와 카드를 비교합니다. 낮은 쪽이 탈락!';

  @override
  String get llDescHandmaid => '4 · 시녀: 다음 턴까지 모든 효과로부터 보호받습니다.';

  @override
  String get llDescPrince => '5 · 왕자: 상대의 카드를 버리게 합니다. 공주를 버리면 탈락!';

  @override
  String get llDescKing => '6 · 왕: 상대와 카드를 교환합니다.';

  @override
  String get llDescCountess => '7 · 백작부인: 왕이나 왕자와 함께 들고 있으면 반드시 내야 합니다.';

  @override
  String get llDescPrincess => '8 · 공주: 이 카드를 내면 즉시 탈락합니다!';

  @override
  String get maintenanceTitle => '서버 점검 중';

  @override
  String maintenanceCountdown(String time) {
    return '남은 시간: $time';
  }

  @override
  String get maintenanceRetry => '재시도';

  @override
  String get maintenanceEnded => '점검 종료, 재연결 중...';

  @override
  String get goldHistoryShopPurchase => '상점 구매';

  @override
  String get goldHistoryIapPurchase => '골드 충전';

  @override
  String get goldHistoryAttendance => '출석 보상';

  @override
  String get goldHistoryPushCampaign => '푸시 이벤트 보상';

  @override
  String attendanceBannerTitle(int day) {
    return '오늘의 출석! $day일차';
  }

  @override
  String attendanceBannerSubtitle(int reward) {
    final intl.NumberFormat rewardNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String rewardString = rewardNumberFormat.format(reward);

    return '+$rewardString골드 받기';
  }

  @override
  String attendanceBannerCompletedTitle(int day) {
    return '$day일차 출석 완료! 🎉';
  }

  @override
  String get attendanceBannerCompletedSubtitle => '내일 또 받으러 오세요';

  @override
  String get attendanceDialogTitle => '출석 체크';

  @override
  String attendanceResetInfo(String clock) {
    return '매일 $clock 에 초기화';
  }

  @override
  String get attendanceDoneToday => '오늘 출석 완료! 내일 또 받으러 오세요 🎉';

  @override
  String get attendanceClaiming => '처리 중...';

  @override
  String attendanceWatchAdAndClaim(int reward) {
    final intl.NumberFormat rewardNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String rewardString = rewardNumberFormat.format(reward);

    return '광고 보고 $rewardString골드 받기';
  }

  @override
  String get attendanceAdNotReady => '광고를 준비하고 있어요. 잠시 뒤에 다시 시도해 주세요.';

  @override
  String get attendanceAdLoading => '광고를 준비하고 있어요…';

  @override
  String get goldHistoryIapRefund => '골드 환불';

  @override
  String get goldHistoryLeaveDefeat => '탈주 패배';

  @override
  String get goldHistoryRankedWin => '랭크전 승리';

  @override
  String get goldHistoryCasualWin => '일반전 승리';

  @override
  String get goldHistoryDraw => '무승부 종료';

  @override
  String get goldHistoryRankedLoss => '랭크전 패배';

  @override
  String get goldHistoryCasualLoss => '일반전 패배';

  @override
  String get goldHistoryAdReward => '광고 보상';

  @override
  String get goldHistorySeasonReward => '시즌 보상';

  @override
  String get goldHistorySkLeaveDefeat => '스컬킹 탈주 패배';

  @override
  String get goldHistorySkRankedWin => '스컬킹 랭크전 승리';

  @override
  String get goldHistorySkCasualWin => '스컬킹 일반전 승리';

  @override
  String get goldHistorySkRankedLoss => '스컬킹 랭크전 패배';

  @override
  String get goldHistorySkCasualLoss => '스컬킹 일반전 패배';

  @override
  String get goldHistoryMightyLeaveDefeat => '마이티 탈주 패배';

  @override
  String get goldHistoryMightyRankedWin => '마이티 랭크전 승리';

  @override
  String get goldHistoryMightyCasualWin => '마이티 일반전 승리';

  @override
  String get goldHistoryMightyRankedLoss => '마이티 랭크전 패배';

  @override
  String get goldHistoryMightyCasualLoss => '마이티 일반전 패배';

  @override
  String get goldHistoryAdminGrant => '관리자 지급';

  @override
  String get goldHistoryAdminDeduct => '관리자 차감';

  @override
  String goldHistoryFinalScore(String scoreA, String scoreB) {
    return '최종 점수 $scoreA:$scoreB';
  }

  @override
  String goldHistorySeasonRank(String rank) {
    return '시즌 $rank등';
  }

  @override
  String goldHistorySkRankScore(String rank, String score) {
    return '$rank위 ($score점)';
  }

  @override
  String goldHistoryAdminBy(String admin) {
    return '관리자: $admin';
  }

  @override
  String get adminCenterTitle => '관리자 센터';

  @override
  String get adminTabInquiries => '문의';

  @override
  String get adminTabReports => '신고';

  @override
  String get adminTabUsers => '유저';

  @override
  String get adminActiveUsers => '접속자';

  @override
  String get adminPendingInquiries => '대기 문의';

  @override
  String get adminPendingReports => '대기 신고';

  @override
  String get adminTotalUsers => '전체 유저';

  @override
  String get adminTodayRevenue => '오늘 순매출(추정)';

  @override
  String get adminNewUsersToday => '오늘 가입자';

  @override
  String get adminWeeklyActives => '주간 활성자';

  @override
  String get adminCasualGames => '일반 게임';

  @override
  String get adminRankedGames => '랭크 게임';

  @override
  String get adminJoinedAt => '가입일시';

  @override
  String get adminLastLogin => '최근 로그인';

  @override
  String get adminNoUsers => '표시할 유저가 없습니다';

  @override
  String get adminSearchHint => '닉네임으로 검색';

  @override
  String get adminSearch => '검색';

  @override
  String get adminOnline => '온라인';

  @override
  String get adminOffline => '오프라인';

  @override
  String get adminUser => '유저';

  @override
  String get adminSubject => '제목';

  @override
  String get adminNote => '메모';

  @override
  String get adminResolved => '해결됨';

  @override
  String get adminReviewed => '확인됨';

  @override
  String get adminBasicInfo => '기본 정보';

  @override
  String get adminUsername => '닉네임';

  @override
  String get adminRating => '레이팅';

  @override
  String get adminGold => '골드';

  @override
  String get adminRecord => '전적';

  @override
  String get adminStatus => '상태';

  @override
  String get adminCurrentRoom => '현재 방';

  @override
  String get adminGoldAdjust => '골드 조정';

  @override
  String get adminGoldAmount => '금액';

  @override
  String get adminGoldHint => '양의 정수를 입력하세요';

  @override
  String get adminGoldValidation => '유효한 양의 정수를 입력하세요';

  @override
  String get adminGrant => '지급';

  @override
  String get adminDeduct => '차감';

  @override
  String adminReportCount(int count) {
    return '신고 $count건';
  }

  @override
  String adminReportRoom(String roomId) {
    return '방: $roomId';
  }

  @override
  String adminInquiryTitle(int id) {
    return '문의 #$id';
  }

  @override
  String adminReportTitle(String nickname) {
    return '신고: $nickname';
  }

  @override
  String adminWinLoss(int wins, int losses) {
    return '$wins승 $losses패';
  }

  @override
  String get profileAllGames => '전체';

  @override
  String get profileBotSubtitle => '봇';

  @override
  String get profileBotHeadline => 'AI 상대';

  @override
  String get profileBotBody => '봇은 계정이 아니라서 전적이 없고, 친구 추가·차단·신고 대상이 아닙니다.';

  @override
  String spectatorCardCount(int count) {
    return '$count장';
  }

  @override
  String spectatorTargetScore(int score) {
    return '목표 $score점';
  }

  @override
  String get lobbyShareSheetTitle => '방 공유';

  @override
  String get lobbyShareCopyLink => '링크 복사';

  @override
  String get lobbyShareKakao => '카카오톡으로 공유';

  @override
  String get lobbyShareCopied => '클립보드에 복사되었습니다';

  @override
  String get lobbySwitchToSpectator => '관전자로 전환';

  @override
  String get lobbySwitchToSpectatorDesc => '내 자리를 비우고 관전만 합니다';

  @override
  String get lobbyRoomTools => '대기실 도구';

  @override
  String get lobbyRoomPlaying => '게임 중';

  @override
  String get lobbyNoRoomsForFilter => '이 게임의 방이 없어요\n전체를 눌러 다른 게임도 보세요';

  @override
  String get lobbyAllowSpectators => '관전 허용';

  @override
  String get lobbyAllowSpectatorsDesc =>
      '다른 사람이 이 방을 관전할 수 있습니다. 끄면 아무도 들어올 수 없습니다.';

  @override
  String get profilePhotoViewLarge => '사진 크게 보기';

  @override
  String get profilePhotoDelete => '사진 삭제';

  @override
  String get profilePhotoDeleteConfirm =>
      '프로필 사진을 삭제할까요? 남은 이용 기간에는 다시 올릴 수 있습니다.';

  @override
  String get profilePhotoDeleted => '프로필 사진을 삭제했습니다';

  @override
  String get gameTapToClose => '화면을 탭하면 닫힙니다';

  @override
  String get profilePhotoUploadNotice =>
      '올린 사진은 자동 검사를 거쳐 다른 이용자에게 공개됩니다. 타인의 사진이나 부적절한 이미지는 등록할 수 없습니다.';

  @override
  String get shopChargeGold => '골드 충전';

  @override
  String get shopAdWatchTitle => '광고 보고 50골드';

  @override
  String shopAdWatchProgress(int current, int max) {
    return '오늘 $current/$max회';
  }

  @override
  String get shopAdRewardDoneSubtitle => '내일 다시 받을 수 있어요';

  @override
  String get profilePrivateTitle => '프로필 비공개 유저입니다';

  @override
  String get profilePrivateBadge => '비공개';

  @override
  String get profilePrivateBody => '친구에게만 전적을 공개하고 있어요';

  @override
  String get profilePrivateHidePhoto => '사진 비공개';

  @override
  String get profilePrivateHidePhotoDesc =>
      '켜면 대기실과 게임 화면에 보이는 프로필 사진까지 친구가 아닌 사람에게 숨겨집니다';

  @override
  String get shopPreviewLabel => '적용 미리보기';

  @override
  String get shopPreviewNickname => '닉네임';

  @override
  String get shopButtonUnequip => '해제';

  @override
  String get customTitleEditTitle => '커스텀 칭호';

  @override
  String get customTitleHint => '예: 용사 (4글자까지)';

  @override
  String get customTitleRule => '한글·영문·숫자만, 4글자까지. 이모지·특수문자·공백은 쓸 수 없습니다.';

  @override
  String get customTitleColorLabel => '색상';

  @override
  String get customTitlePreviewLabel => '미리보기';

  @override
  String get customTitleSave => '적용';

  @override
  String get customTitleButton => '칭호 만들기';

  @override
  String get customTitleSaved => '칭호가 적용되었습니다';

  @override
  String get gameReportReasonTitle => '부적절한 칭호';

  @override
  String get gameReportDetailLabel => '상세 내용 (선택)';

  @override
  String get shopFeatureInUse => '사용 중';

  @override
  String get shopFeatureOff => '사용 안 함';

  @override
  String get shopPurchaseDonePassive2 =>
      '구매가 완료되었습니다.\n구매 즉시 적용되며 만료일까지 유지됩니다. 인벤토리에서 잠시 끄고 켤 수 있습니다.';

  @override
  String get shopCategoryProfile => '프로필';

  @override
  String get shopCustomTitleSample => '커스텀칭호';

  @override
  String get shopFeatureDisableTitle => '사용 중지할까요?';

  @override
  String get shopFeatureDisableBody =>
      '사용을 중지해도 이용 기간은 계속 소모되며, 만료일은 그대로입니다. 언제든 다시 사용할 수 있습니다.';

  @override
  String get shopFeatureDisableConfirm => '사용 중지';

  @override
  String get shopFeatureEnableTitle => '다시 사용할까요?';

  @override
  String get shopFeatureEnableBody => '바로 적용됩니다. 이용 기간은 만료일까지입니다.';

  @override
  String get shopFeatureEnableConfirm => '사용하기';

  @override
  String get goldChargeTitle => '골드 충전';

  @override
  String get goldPaymentProcessing => '결제 처리 중입니다...';

  @override
  String get goldPaymentAlreadyProcessed => '이미 처리된 결제입니다.';

  @override
  String get goldPaymentComplete => '결제 완료';

  @override
  String goldGranted(String amount) {
    return '+$amount 골드가 지급되었습니다';
  }

  @override
  String goldBalanceNow(String amount) {
    return '보유 골드 $amount';
  }

  @override
  String goldPaymentFailed(String message) {
    return '결제 실패: $message';
  }

  @override
  String get goldStoreLoadFailed => '스토어에서 상품 정보를 불러오지 못했습니다.';

  @override
  String goldPurchaseStartFailed(String error) {
    return '결제를 시작할 수 없습니다: $error';
  }

  @override
  String get goldIapUnavailable => '이 기기에서는 인앱결제를 사용할 수 없습니다.';

  @override
  String get goldNoProducts => '판매 중인 골드 상품이 없습니다.';

  @override
  String get goldUnit => '골드';

  @override
  String get goldBestValue => '최대 혜택';

  @override
  String goldBonusIncluded(String bonus) {
    return '보너스 +$bonus 포함';
  }

  @override
  String get goldNoticeTitle => '구매 전 안내';

  @override
  String get goldNoticeBody =>
      '• 골드는 게임 내에서만 사용하는 유료 디지털 콘텐츠이며 현금 환전·환급·양도가 불가합니다.\n• 결제 즉시 사용 가능한 콘텐츠로, 이미 사용한 골드는 청약철회(환불) 대상에서 제외됩니다.';

  @override
  String get goldNoticeMore => '환불·결제 문의 등 자세한 안내';

  @override
  String get goldNoticeDetails =>
      '• 환불·결제취소는 Apple App Store / Google Play의 정책 및 절차에 따릅니다.\n• 미성년자는 법정대리인의 동의 후 결제해야 하며, 동의 없는 결제는 취소될 수 있습니다.\n• 결제 관련 문의: 설정 > 문의하기 > \'결제·환불\'\n• 판매자 정보 및 환불 정책 상세는 설정의 이용약관·개인정보처리방침에 표기됩니다.';

  @override
  String get goldBankSectionTitle => '계좌이체로 구매';

  @override
  String get goldBankHowTo =>
      '아래 계좌로 입금하신 뒤, 구매할 상품의 [입금 확인] 버튼을 눌러주세요. 입금자명은 실제 이체에 찍힌 이름 그대로 입력해 주세요.';

  @override
  String get goldBankLabelBank => '은행';

  @override
  String get goldBankLabelAccount => '계좌번호';

  @override
  String get goldBankLabelHolder => '예금주';

  @override
  String get goldBankCopy => '복사';

  @override
  String get goldBankCopied => '계좌번호를 복사했습니다';

  @override
  String get goldBankConfirm => '입금 확인';

  @override
  String get goldBankDialogTitle => '입금 확인 요청';

  @override
  String goldBankDialogAmount(Object price) {
    return '$price 입금 후 요청해 주세요';
  }

  @override
  String get goldBankDepositorLabel => '입금자명';

  @override
  String get goldBankDepositorHint => '실제 입금하신 분 성함 그대로';

  @override
  String get goldBankSubmit => '요청 보내기';

  @override
  String get goldBankRequestSent => '입금 확인 요청을 보냈습니다. 관리자 확인 후 골드가 지급됩니다.';

  @override
  String get goldBankRequestTimeout => '서버 응답이 없습니다. 잠시 후 다시 시도해 주세요.';

  @override
  String get goldBankUnavailable => '계좌이체 구매는 현재 준비 중입니다.';

  @override
  String get goldBankManualNotice =>
      '계좌이체는 자동 처리되지 않습니다. 관리자가 입금을 확인한 뒤 골드를 지급하므로 시간이 걸릴 수 있습니다.';

  @override
  String get appForceUpdateBodyWeb => '새 버전이 배포됐어요.\n새로고침하면 바로 이어서 즐길 수 있어요!';

  @override
  String get appForceUpdateButtonWeb => '새로고침';

  @override
  String get loginGetTheApp => '앱으로도 즐길 수 있어요';

  @override
  String get goldHistoryBankDeposit => '입금 확인';

  @override
  String get goldBankContactChannel => '입금 문의 (카카오 채널)';

  @override
  String get midJoinButton => '게임 참여하기';

  @override
  String get midJoinConfirmTitle => '중도참여할까요?';

  @override
  String get midJoinConfirmBody =>
      '봇 자리 중 하나를 무작위로 이어받아 지금 진행 중인 판에 바로 참여합니다. 봇이 이미 선언하거나 낸 것은 되돌릴 수 없습니다.';

  @override
  String get midJoinConfirmOk => '참여하기';

  @override
  String get midLeaveButton => '중도탈주';

  @override
  String get midLeaveConfirmTitle => '중도탈주할까요?';

  @override
  String midLeaveConfirmBody(int minutes) {
    return '내 자리를 봇이 이어받고 게임은 계속됩니다. 전적에는 탈주로 기록되며, $minutes분 동안 다른 판에 중도참여할 수 없습니다.';
  }

  @override
  String get midLeaveConfirmOk => '탈주하기';

  @override
  String get midJoinRoomBadge => '중도참여 가능';

  @override
  String get midJoinCreateOption => '중도참여 허용';

  @override
  String get midJoinCreateOptionHint =>
      '관전자가 봇 자리를 이어받아 진행 중인 판에 들어올 수 있습니다. 참여한 사람은 중도탈주도 할 수 있습니다.';

  @override
  String midJoinNoticeJoined(String player) {
    return '$player님이 중도참여했습니다';
  }

  @override
  String midJoinNoticeLeft(String player, String bot) {
    return '$player님이 중도탈주하여 $bot이(가) 대신합니다';
  }

  @override
  String midJoinNoticeKicked(String player, String bot) {
    return '$player님이 자리를 비워 $bot(으)로 교체되었습니다';
  }

  @override
  String get lobbyRoomRules => '방 규칙';

  @override
  String get lobbyAppliesImmediately => '바로 적용됩니다';

  @override
  String get lobbyRoomWaiting => '대기 중';

  @override
  String get attendanceAppOnlyCta => '앱에서 참여 가능';

  @override
  String get lobbyRandomAdjTichu =>
      '즐거운|신나는|열정의|화끈한|행운의|전설의|최강|무적|느긋한|치열한|우아한|짜릿한|은밀한|눈부신|용감한|고요한|기묘한|황금빛';

  @override
  String get lobbyRandomNounTichu =>
      '티츄방|카드판|승부|한판|게임|대결|도전|파티|모임|무대|자리|결전|한마당|카드놀이|테이블|리그';

  @override
  String get lobbyRandomAdjSk =>
      '무시무시한|전설의|무적의|잔혹한|탐욕의|최강|폭풍의|대담한|안개낀|저주받은|황금빛|칠흑의|파도치는|무모한|굶주린|떠도는';

  @override
  String get lobbyRandomNounSk =>
      '해적선|보물섬|항해|약탈|선장|해전|모험|크라켄|난파선|나침반|등대|물보라|해적기|심해|선착장|폭풍우';

  @override
  String get lobbyRandomAdjMighty =>
      '기세등등한|비장한|치밀한|화려한|과감한|고독한|영리한|담대한|불꽃같은|냉철한|호쾌한|은밀한|당당한|노련한|무모한|우직한';

  @override
  String get lobbyRandomNounMighty =>
      '마이티방|기루다|주공|한판|공약|대결|승부|프렌드|판돈|명승부|한마당|대전|자리|무대|결전|테이블';

  @override
  String get lobbyRandomAdjLl =>
      '은밀한|달콤한|수줍은|설레는|다정한|우아한|비밀의|조용한|간질간질한|애틋한|사랑스런|살며시|아련한|포근한|귀여운|반짝이는';

  @override
  String get lobbyRandomNounLl =>
      '연애편지|밀회|고백|편지함|장미|비밀|속삭임|찻집|정원|무도회|왕궁|초대장|봉투|약속|산책|쪽지';

  @override
  String get trickCardDragon => '드래곤';

  @override
  String get trickCardPhoenix => '봉황';

  @override
  String get trickCardMahjong => '새';

  @override
  String get trickCardDog => '개';

  @override
  String trickPhoenixOver(String beat) {
    return '봉황 $beat';
  }

  @override
  String trickPair(String rank) {
    return '$rank 페어';
  }

  @override
  String trickTriple(String rank) {
    return '$rank 트리플';
  }

  @override
  String trickFullHouse(String rank) {
    return '$rank 풀하우스';
  }

  @override
  String trickStraight(String rank, int count) {
    return '$rank스트레이트($count장)';
  }

  @override
  String trickSteps(String rank, int count) {
    return '$rank스텝($count장)';
  }

  @override
  String trickBombFour(String rank) {
    return '$rank 포카드 폭탄';
  }

  @override
  String trickBombStraightFlush(String rank, int count) {
    return '$rank 스티플 폭탄($count장)';
  }

  @override
  String trickCallSuffix(String rank) {
    return '콜$rank';
  }

  @override
  String shopSaleWindow(String window) {
    return '판매기간 $window';
  }

  @override
  String get couponSectionTitle => '쿠폰';

  @override
  String get couponRedeemTitle => '쿠폰 등록';

  @override
  String get couponRedeemHint => '쿠폰에 적힌 코드를 그대로 입력하세요. 대소문자와 띄어쓰기는 상관없어요.';

  @override
  String get couponCodeLabel => '쿠폰 코드';

  @override
  String get couponRedeemButton => '등록';

  @override
  String couponRewardGold(int amount) {
    return '골드 $amount 받았습니다';
  }

  @override
  String get couponRewardItem => '아이템이 보관함에 들어왔습니다';

  @override
  String couponRewardItemDays(int days) {
    return '아이템을 $days일간 사용할 수 있습니다';
  }

  @override
  String couponRewardItemNamed(String name) {
    return '$name 받았습니다';
  }

  @override
  String couponRewardItemNamedDays(String name, int days) {
    return '$name · $days일간 사용 가능';
  }

  @override
  String get couponInNotice => '쿠폰 있음';

  @override
  String get couponCopied => '코드를 복사했습니다';

  @override
  String get marketingConsentTitle => '이벤트 소식 받을까요?';

  @override
  String get marketingConsentBody =>
      '할인, 이벤트, 쿠폰 소식을 푸시로 보내드립니다. 푸시를 눌러 들어오면 골드 같은 보상을 드리는 이벤트도 있어요.';

  @override
  String get marketingConsentNote =>
      '광고성 정보 수신 동의입니다. 언제든 설정 > 알림에서 끌 수 있고, 밤 9시~아침 8시에는 보내지 않습니다. 게임 알림(친구 요청 등)은 이 설정과 무관합니다.';

  @override
  String get marketingConsentAccept => '받을게요';

  @override
  String get marketingConsentDecline => '괜찮아요';

  @override
  String get settingsMarketingPush => '이벤트·혜택 알림';

  @override
  String get settingsMarketingPushHint => '광고성 정보 수신 동의. 밤 9시~아침 8시에는 보내지 않습니다';

  @override
  String get settingsAttendancePush => '출석 알림';

  @override
  String get settingsAttendancePushHint => '저녁 7시, 아직 출석보상을 안 받았으면 알려드려요';

  @override
  String get settingsAttendancePushBlocked => '이벤트·혜택 알림을 켜면 받을 수 있어요';

  @override
  String get pushRewardTitle => '보상을 받았어요!';

  @override
  String pushRewardGold(int gold) {
    return '$gold 골드가 지급되었어요';
  }

  @override
  String get pushRewardItem => '아이템이 지급되었어요';

  @override
  String get settingsMarketingPushBlocked =>
      '푸시 알림이 꺼져 있어 지금은 보내지 않습니다. 위 알림을 켜면 다시 받습니다';

  @override
  String get marketingSenderName => '티츄 온라인';

  @override
  String get marketingConfirmTitle => '이벤트 알림, 계속 받으시겠어요?';

  @override
  String get marketingConfirmBody =>
      '광고성 정보 수신에 동의하신 지 2년이 지나, 법에 따라 동의 여부를 다시 확인드립니다.';

  @override
  String get marketingConfirmSenderLabel => '보내는 곳';

  @override
  String get marketingConfirmDateLabel => '동의한 날';

  @override
  String get marketingConfirmStatusLabel => '현재 상태';

  @override
  String get marketingConfirmStatusValue => '수신 동의함';

  @override
  String get marketingConfirmKeep => '계속 받을게요';

  @override
  String get marketingConfirmStop => '그만 받을게요';

  @override
  String get lobbyFilterAll => '전체';

  @override
  String get friendsLastSeenJustNow => '방금 전까지 접속';

  @override
  String friendsLastSeenMinutes(int n) {
    return '$n분 전 접속';
  }

  @override
  String friendsLastSeenHours(int n) {
    return '$n시간 전 접속';
  }

  @override
  String friendsLastSeenDays(int n) {
    return '$n일 전 접속';
  }

  @override
  String get friendsLastSeenLongAgo => '한 달 이상 전 접속';

  @override
  String get chatToday => '오늘';

  @override
  String get chatYesterday => '어제';

  @override
  String chatDate(int y, int m, int d) {
    return '$y년 $m월 $d일';
  }

  @override
  String get shopSheetCreateTitle => '칭호 만들기';

  @override
  String get shopSheetRegisterPhoto => '사진 등록하기';

  @override
  String get shopSheetEquipped => '장착 중';

  @override
  String get mailboxTitle => '우편함';

  @override
  String get mailboxEmpty => '받은 편지가 없습니다';

  @override
  String get mailboxEmptyHint => '운영진이 보낸 편지가 여기에 도착합니다.';

  @override
  String get mailboxUnreadBadge => '새 편지';

  @override
  String mailboxRewardGold(String amount) {
    return '$amount 골드';
  }

  @override
  String mailboxRewardItem(String item) {
    return '$item';
  }

  @override
  String mailboxRewardDays(int days) {
    return '$days일';
  }

  @override
  String get mailboxClaim => '받기';

  @override
  String get mailboxClaimed => '받음';

  @override
  String get mailboxExpired => '기간 종료';

  @override
  String mailboxExpiresAt(String date) {
    return '$date까지 받기';
  }

  @override
  String get mailboxClaimedToast => '보상을 받았습니다';

  @override
  String get mailboxFrom => '티츄 온라인 운영팀';

  @override
  String get mailboxLoadFailed => '우편함을 불러오지 못했습니다';

  @override
  String mailboxRetention(int days) {
    return '편지는 받은 지 $days일이 지나면 자동으로 삭제됩니다.';
  }

  @override
  String get mailboxDelete => '삭제';

  @override
  String get mailboxDeleteConfirm => '이 편지를 지울까요?';

  @override
  String get mailboxDeleteConfirmBody => '우편함에서 사라지며 되돌릴 수 없습니다.';

  @override
  String get mailboxDeleted => '편지를 지웠습니다';

  @override
  String get mailboxCancel => '취소';

  @override
  String get goldHistoryMailClaim => '우편함 수령';

  @override
  String get goldHistoryMailClaimed => '수령완료';

  @override
  String get lobbyTakeSeat => '착석';

  @override
  String get lobbySpectatorLabel => '관전자';

  @override
  String lobbySpectatorMore(int count) {
    return '외 $count명';
  }

  @override
  String get rulesTichuComboSingle => '싱글 (1장)';

  @override
  String get rulesTichuComboPair => '페어 (같은 숫자 2장)';

  @override
  String get rulesTichuComboTriple => '트리플 (같은 숫자 3장)';

  @override
  String get rulesTichuComboFullHouse => '풀하우스 (트리플 + 페어)';

  @override
  String get rulesTichuComboStraight => '스트레이트 (연속 5장 이상)';

  @override
  String get rulesTichuComboPairSeq => '연속 페어 (연속된 2쌍 이상)';

  @override
  String get rulesTichuComboBombFour => '포카드 폭탄 (같은 숫자 4장)';

  @override
  String get rulesTichuComboBombStraightFlush =>
      '스트레이트 플러시 폭탄 (같은 문양 연속 5장 이상)';

  @override
  String get rulesSkLeadDemoTitle => '리드 수트 예시';

  @override
  String get rulesSkLeadDemoEscape =>
      '도주가 먼저 나와도 다음에 나온 숫자 카드가 리드 수트를 정합니다. 보라 카드가 있다면 따라 내야 합니다.';

  @override
  String get rulesSkLeadDemoEscapeTag => '리드 수트: 보라';

  @override
  String get rulesSkLeadDemoPirate =>
      '해적·인어·스컬킹·크라켄·흰고래가 숫자 카드보다 먼저 나오면 리드 수트가 없습니다. 이후에는 자유롭게 낼 수 있습니다.';

  @override
  String get rulesSkLeadDemoPirateTag => '리드 수트 없음 · 자유롭게';

  @override
  String get rulesSkLootDemo =>
      '보물을 낸 사람과 그 트릭을 이긴 사람이 동맹이 됩니다. 라운드가 끝났을 때 두 사람 모두 비드에 성공해야 각자 보물 1장당 +20점을 얻습니다.';

  @override
  String get rulesSkLootDemoTag => '둘 다 비드 성공 → 각 +20';

  @override
  String get rulesTichuCardGuideTitle => '카드 구성 및 효과 (총 56장)';

  @override
  String get rulesSkCardGuideTitle => '카드 구성 및 효과 (기본 총 66장)';

  @override
  String get rulesLlCardGuideTitle => '카드 구성 및 효과 (총 16장)';

  @override
  String shopNeedMoreGold(String amount) {
    return '골드가 $amount 부족해요';
  }

  @override
  String get shopTapToPlay => '지금 바로 써 볼까요?';

  @override
  String get goldTabHistory => '내역';

  @override
  String get goldTabEarn => '얻는 법';

  @override
  String get goldFilterAll => '전체';

  @override
  String get goldFilterGain => '획득';

  @override
  String get goldFilterSpend => '사용';

  @override
  String goldSummaryRecent(int count) {
    return '최근 $count건 기준';
  }

  @override
  String get goldDateToday => '오늘';

  @override
  String get goldDateYesterday => '어제';

  @override
  String attendanceProgress(int done) {
    return '$done/7일 출석';
  }

  @override
  String settingsDeleteTypeNickname(String nickname) {
    return '실수로 탈퇴하는 것을 막기 위해, 현재 닉네임 \"$nickname\"을(를) 똑같이 입력해 주세요.';
  }

  @override
  String get settingsDeleteNicknameHint => '닉네임 입력';

  @override
  String get mailboxClaimAll => '모두 받기';

  @override
  String lobbyNeedMorePlayers(int count) {
    return '$count명 더 모이면 시작할 수 있어요';
  }

  @override
  String get lobbyRoomInfoSeats => '자리';

  @override
  String get missionsTitle => '미션';

  @override
  String get missionsTokenName => '미션 토큰';

  @override
  String missionsTokenCount(String n) {
    return '$n개';
  }

  @override
  String missionsTodayEarned(String n, String max) {
    return '오늘 고른 미션 $n/$max';
  }

  @override
  String missionsActiveHeader(String n) {
    return '진행 중 ($n개)';
  }

  @override
  String get missionsActiveEmpty => '아래 후보에서 미션을 받아 보세요';

  @override
  String get missionsOffersHeader => '오늘의 후보';

  @override
  String get missionsPick => '받기';

  @override
  String get missionsPicked => '진행 중';

  @override
  String get missionsDone => '완료';

  @override
  String missionsReroll(String n) {
    return '새로고침 ($n회 남음)';
  }

  @override
  String get missionsRerollUsed => '오늘 새로고침 끝';

  @override
  String missionsExpiresOn(String date) {
    return '$date까지';
  }

  @override
  String missionsRewardTokens(String n) {
    return '+$n';
  }

  @override
  String get missionsStreakTitle => '연속 달성';

  @override
  String missionsStreakProgress(String n, String target) {
    return '$n/$target일';
  }

  @override
  String missionsStreakHint(String target, String bonus) {
    return '하루에 미션을 1개 이상 깨면 이어져요. $target일을 채우면 보너스 토큰 $bonus개!';
  }

  @override
  String get missionsStreakToday => '오늘 달성 완료';

  @override
  String missionsRules(String n, String max) {
    return '사람이 $n명 이상 있는 판만 인정돼요. 미션은 하루에 $max개까지 고를 수 있어요.';
  }

  @override
  String get missionsTierEasy => '쉬움';

  @override
  String get missionsTierNormal => '보통';

  @override
  String get missionsTierHard => '어려움';

  @override
  String get missionsOpenShop => '토큰 상점';

  @override
  String missionsErrTooMany(String max) {
    return '오늘은 미션을 $max개까지만 고를 수 있어요';
  }

  @override
  String get missionsErrAlready => '이미 받은 미션이에요';

  @override
  String get missionsErrGeneric => '처리하지 못했어요. 잠시 뒤 다시 해 주세요';

  @override
  String get missionsLoadFailed => '미션을 불러오지 못했어요';

  @override
  String get missionsRetry => '다시 불러오기';

  @override
  String missionCompletedToast(String name) {
    return '미션 완료! $name';
  }

  @override
  String missionCompletedTokens(String n) {
    return '토큰 +$n';
  }

  @override
  String missionCompletedStreak(String n) {
    return '연속 달성 보너스 +$n';
  }

  @override
  String get missionsGameTichu => '티츄';

  @override
  String get missionsGameMighty => '마이티';

  @override
  String get missionsGameSkullKing => '스컬킹';

  @override
  String get missionsGameLoveLetter => '러브레터';

  @override
  String get tokenShopTitle => '토큰 상점';

  @override
  String get tokenShopBalance => '보유 토큰';

  @override
  String get tokenShopHint =>
      '토큰은 미션을 깨야만 얻을 수 있고, 이 상점에서만 쓸 수 있어요. 이미 가진 상품을 다시 사면 사용 기간이 늘어나요.';

  @override
  String get tokenShopKindRoomHighlight => '방 목록 강조';

  @override
  String get tokenShopKindBubble => '말풍선 스타일';

  @override
  String get tokenShopKindBubblePremium => '말풍선 스타일 (상위)';

  @override
  String get tokenShopKindRoomHighlightDesc => '내가 만든 방이 방 목록에서 눈에 띄어요';

  @override
  String get tokenShopKindBubbleDesc => '내 채팅 말풍선이 좌석 위에서 특별한 모양으로 떠요';

  @override
  String get tokenShopBuy => '구매';

  @override
  String get tokenShopBuying => '구매 중…';

  @override
  String get tokenShopNotForSale => '판매 종료';

  @override
  String get tokenShopExtend => '연장';

  @override
  String tokenShopOwnedUntil(String date) {
    return '$date까지';
  }

  @override
  String get tokenShopEquip => '장착';

  @override
  String get tokenShopEquipped => '장착 중';

  @override
  String get tokenShopUnequip => '해제';

  @override
  String get tokenShopNotEnough => '토큰이 모자라요';

  @override
  String get tokenShopBought => '구매했어요';

  @override
  String get tokenShopEquipDone => '장착했어요';

  @override
  String get tokenShopUnequipDone => '해제했어요';

  @override
  String get tokenShopPreview => '미리보기';

  @override
  String get tokenShopPreviewText => '안녕하세요!';

  @override
  String get tokenShopRoomPreviewName => '예시 방';

  @override
  String tokenShopDays(String n) {
    return '$n일';
  }

  @override
  String get tokenVariantRoomHighlight1 => '금빛 테두리';

  @override
  String get tokenVariantRoomHighlight2 => '반짝이는 별';

  @override
  String get tokenVariantRoomHighlight3 => '분홍 리본';

  @override
  String get tokenVariantRoomHighlight4 => '하늘 구름';

  @override
  String get tokenVariantRoomHighlight5 => '민트 새싹';

  @override
  String get tokenVariantRoomHighlight6 => '보랏빛 달';

  @override
  String get tokenVariantBubbleBasic1 => '빨간 하트';

  @override
  String get tokenVariantBubbleBasic2 => '민트 구름';

  @override
  String get tokenVariantBubbleBasic3 => '노랑 별';

  @override
  String get tokenVariantBubblePremium1 => '용의 불꽃';

  @override
  String get tokenVariantBubblePremium2 => '벚꽃';

  @override
  String get tokenVariantBubblePremium3 => '번개';

  @override
  String get missionsHelpTitle => '미션 이용 안내';

  @override
  String get missionsHelpTokenTitle => '미션 토큰';

  @override
  String get missionsHelpTokenBody =>
      '토큰은 미션을 깨야만 얻을 수 있어요. 토큰 상점에서만 쓸 수 있고, 돈이나 골드로는 살 수 없어요.';

  @override
  String get missionsHelpAcceptTitle => '먼저 \"받기\"를 눌러야 해요';

  @override
  String get missionsHelpAcceptBody =>
      '오늘의 후보에서 \"받기\"를 누른 미션만 진행돼요. 받기 전에 한 플레이는 인정되지 않아요. 받은 당일(한국 시간 자정까지)에 깨야 하고, 다음 날이 되면 사라져서 0부터 다시 시작해요.';

  @override
  String missionsHelpHumansTitle(String n) {
    return '사람이 $n명 이상인 판만 인정돼요';
  }

  @override
  String get missionsHelpHumansBody =>
      '봇만 있거나 사람이 한 명뿐인 방, 관전 중인 판은 인정되지 않아요. \"한 판 끝까지 하기·이기기\" 미션은 중간에 나가지 않고 끝까지 마친 판만 인정돼요.';

  @override
  String get missionsHelpCapTitle => '하루에 고를 수 있는 미션';

  @override
  String missionsHelpCapBody(String max) {
    return '미션은 하루에 최대 $max개까지 고를 수 있어요(한국 시간 자정에 새로 시작). 한 번 고른 미션은 바꿀 수 없으니 신중하게 골라 주세요.';
  }

  @override
  String get missionsHelpStreakTitle => '연속 달성 보너스';

  @override
  String missionsHelpStreakBody(String target, String bonus) {
    return '하루에 미션을 1개 이상 깨면 연속으로 쳐요. $target일을 채우면 보너스 토큰 $bonus개를 줘요. 하루를 건너뛰면 처음부터 다시 시작해요.';
  }

  @override
  String get missionsHelpResetTitle => '매일 바뀌어요';

  @override
  String get missionsHelpResetBody =>
      '오늘의 후보는 매일 새로 나와요(한국 시간 자정). 마음에 안 들면 게임마다 하루 한 번 새로고침할 수 있어요.';

  @override
  String get missionsHelpClose => '알겠어요';

  @override
  String get tokenHistoryTitle => '토큰 내역';

  @override
  String get tokenHistoryEmpty => '아직 토큰 내역이 없어요. 미션을 깨면 여기에 쌓여요.';

  @override
  String get tokenHistoryMore => '더 보기';

  @override
  String get tokenHistoryStreak => '연속 달성 보너스';

  @override
  String tokenHistoryShop(String name) {
    return '상점 구매: $name';
  }

  @override
  String get tokenHistoryAdminGrant => '운영자 지급';

  @override
  String get tokenHistoryAdminRevoke => '운영자 회수';

  @override
  String tokenHistoryBalance(String n) {
    return '보유 $n';
  }

  @override
  String get missionsExpiresToday => '오늘 자정까지';

  @override
  String missionCompletedMulti(String n) {
    return '미션 $n개 완료!';
  }

  @override
  String get missionTichuPlay => '티츄 5판 하기 (끝까지 마친 판만 인정)';

  @override
  String get missionTichuWin => '티츄 3판 연속 이기기 (한 판이라도 지면 처음부터)';

  @override
  String get missionTichuWinStreak4 => '티츄 5판 연속 이기기 (한 판이라도 지면 처음부터)';

  @override
  String get missionTichuOnetwo => '원투 피니시 2번 연속 하기 (우리 팀이 1등·2등)';

  @override
  String get missionTichuDogFinish => '개 카드로 마무리하며 패 털기 (1등·2등일 때만 인정)';

  @override
  String get missionTichuBomb50 => '폭탄으로 이긴 트릭에서 점수 50점 얻기';

  @override
  String get missionTichuStraightWin => '스트레이트로 트릭 4번 이기기';

  @override
  String get missionTichuFullhouseWin => '풀하우스로 트릭 4번 이기기';

  @override
  String get missionTichuStepsWin => '연속 페어로 트릭 3번 이기기';

  @override
  String get missionTichuBombPlay => '폭탄 5번 내기';

  @override
  String get missionTichuFirstOut5 => '한 판에 라운드 1등으로 5번 나가기';

  @override
  String get missionTichuBreakTichu =>
      '한 판에 상대 팀의 티츄 2번 막아 내기 (선언한 상대가 1등을 못 하게)';

  @override
  String get missionTichuStraight8 => '8장 이상 스트레이트 내기';

  @override
  String get missionTichuStraight10 => '10장 이상 스트레이트 내기';

  @override
  String get missionTichuFullhouseK => 'K 풀하우스 또는 A 풀하우스로 트릭 이기기';

  @override
  String get missionTichuFullhouseA => 'A 풀하우스로 이긴 트릭에서 점수 50점 얻기';

  @override
  String get missionTichuStraightFlush => '스트레이트 플러시 폭탄 내기';

  @override
  String get missionTichuPhoenixSingleWin => '봉황을 단독으로 내서 트릭 이기기';

  @override
  String get missionTichuCounterSmall => '상대 팀이 스몰 티츄를 선언했을 때 맞스몰 티츄 성공하기';

  @override
  String get missionTichuCounterLarge => '상대 팀이 라지 티츄를 선언했을 때 맞라지 티츄로 성공하기';

  @override
  String get missionTichuTichuOnetwo => '티츄를 선언하고 우리 팀이 원투 피니시로 끝내기';

  @override
  String get missionMightyPlay => '마이티 5판 하기 (끝까지 마친 판만 인정)';

  @override
  String get missionMightyWin => '마이티 3판 이기기';

  @override
  String get missionMightyWinStreak4 => '마이티 4판 연속 이기기 (한 판이라도 지면 처음부터)';

  @override
  String get missionMightyNt20 => 'NT(노트럼프) 비딩 20점으로 성공하기';

  @override
  String get missionMightyBid18 => '비딩 18점 이상으로 2번 성공하기';

  @override
  String get missionMightyNt => 'NT(노트럼프) 비딩으로 성공하기 (점수 무관)';

  @override
  String get missionMightyAll20 => '여당(주공·친구)으로 점수 카드 20장 모두 먹기';

  @override
  String get missionMightyFriend7 => '친구로 참여해 한 라운드에 점수 7점 이상 먹기';

  @override
  String get missionMightyMightyWin =>
      '마이티 카드로 이긴 트릭에서 점수 2점 이상 먹기 (마이티 점수 포함)';

  @override
  String get missionMightyDillmiss => '딜미스 2회 선언하기';

  @override
  String get missionMightyWin5 => '한 라운드에서 트릭 5번 이상 이기기';

  @override
  String get missionMightyJokerWin => '조커로 트릭 3번 이기기';

  @override
  String get missionMightyDeclarerSuccess => '주공으로 2번 성공하기';

  @override
  String get missionMightyPoint2 => '한 트릭에 점수 카드 2장 이상 먹기';

  @override
  String get missionMightyPoint4 => '한 트릭에 점수 카드 4장 이상 먹기';

  @override
  String get missionMightyPoint5 => '한 트릭에 점수 카드 5장 먹기';

  @override
  String get missionMightyJokerKillFriend => '친구로 참여해 조커콜을 써서 주공의 조커 죽이기';

  @override
  String get missionMightyJokerKillDefender => '야당으로 조커콜을 써서 주공의 조커 죽이기';

  @override
  String get missionSkPlay => '스컬킹 5판 하기 (끝까지 마친 판만 인정)';

  @override
  String get missionSkWin => '스컬킹 3판 1등하기 (3인 이상에서 인정)';

  @override
  String get missionSkWinStreak4 => '스컬킹 4판 연속 1등하기 (한 판이라도 지면 처음부터)';

  @override
  String get missionSkPirates2 => '스컬킹으로 해적 두 명을 한 트릭에 잡기';

  @override
  String get missionSkMermaidKing => '인어로 스컬킹 잡기';

  @override
  String get missionSkTenWin => '숫자 10 카드로 트릭 2번 이기기';

  @override
  String get missionSkBidHit6 => '한 판에 비딩을 6번 이상 정확히 맞추기';

  @override
  String get missionSkBidHit12 => '한 판에 비딩을 10번 모두 정확히 맞추기';

  @override
  String get missionSkZeroHit => '0 비딩 5번 성공하기';

  @override
  String get missionSkPirateWin => '해적으로 트릭 5번 이기기';

  @override
  String get missionSkMermaidWin => '인어로 트릭 3번 이기기';

  @override
  String get missionSkSkullkingWin => '스컬킹으로 트릭 3번 이기기';

  @override
  String get missionLlPlay => '러브레터 5판 하기 (끝까지 마친 판만 인정)';

  @override
  String get missionLlWin => '러브레터 3판 이기기';

  @override
  String get missionLlWinStreak4 => '러브레터 4판 연속 이기기 (한 판이라도 지면 처음부터)';

  @override
  String get missionLlGuardHit => '경비병으로 상대 카드 2번 맞히기';

  @override
  String get missionLlBaronWin => '남작 대결에서 2번 이기기';

  @override
  String get missionLlRoundWin => '라운드 8번 이기기';

  @override
  String get missionLlLastStanding =>
      '압도적으로 승리하기 (다른 사람에게 승리 토큰이 없는 상태에서 게임 승리)';

  @override
  String get missionLlKnockOut6 => '상대 10명 탈락시키기';

  @override
  String get missionsPickHint => '오늘의 미션을 선택하세요!';

  @override
  String get serviceAdRewardSuccessLast =>
      '50골드를 받았어요! 오늘 광고 보상은 모두 받았어요. 내일 또 만나요';

  @override
  String get couponPaste => '붙여넣기';

  @override
  String get couponClearCode => '지우기';

  @override
  String get couponClipboardEmpty => '복사해 둔 코드가 없어요';

  @override
  String get couponRedeemedTitle => '쿠폰이 등록됐어요!';

  @override
  String get couponEnterCode => '코드를 입력해 주세요';

  @override
  String get appForceUpdateLater => '업데이트 후에 다시 만나요!';

  @override
  String get skCardSkullKing => '스컬킹';

  @override
  String skCardPirateNamed(String pirate) {
    return '해적 · $pirate';
  }

  @override
  String get skCardPirate => '해적';

  @override
  String get skCardRascal => '라스칼';

  @override
  String get skCardRosie => '로지';

  @override
  String get skCardBendt => '벤트';

  @override
  String get skCardHarry => '해리';

  @override
  String get skCardJuanita => '후아니타';

  @override
  String get skCardTigress => '티그리스';

  @override
  String get skCardEscape => '도주';

  @override
  String get skCardMermaid => '인어';

  @override
  String get skCardKraken => '크라켄';

  @override
  String get skCardWhiteWhale => '흰고래';

  @override
  String get skCardLoot => '보물';

  @override
  String get lobbyExpPirate => '해적 능력';

  @override
  String get lobbyExpPirateDesc => '고유 능력';

  @override
  String get lobbyExpPirateShort => '해적능력';

  @override
  String get rulesSkExpPirate => '🏴‍☠️ 해적 능력';

  @override
  String get rulesSkExpPirateDesc =>
      '해적 카드 5장은 이 모드와 상관없이 항상 덱에 있습니다. 모드를 켜면 해적 카드로 트릭을 이겼을 때(티그리스로 낸 해적은 제외) 그 해적의 능력을 바로 한 번 쓸 수 있습니다. 마지막 트릭 뒤에는 해리의 능력만 쓸 수 있습니다.';

  @override
  String get skAbilityDescRascal =>
      '트릭을 이기면 0·10·20점 중 하나를 겁니다. 라운드가 끝났을 때 입찰을 맞혔으면 건 점수를 더 받고, 못 맞혔으면 그만큼 잃습니다.';

  @override
  String get skAbilityDescRosie => '트릭을 이기면 다음 트릭을 시작할 사람을 나를 포함해 아무나 지목합니다.';

  @override
  String get skAbilityDescBendt =>
      '트릭을 이기면 남은 카드 더미에서 2장을 가져온 뒤, 손에서 아무 2장을 버립니다.';

  @override
  String get skAbilityDescHarry =>
      '트릭을 이기면 내 입찰을 +1, -1 하거나 그대로 둘 수 있습니다. 마지막 트릭 뒤에도 쓸 수 있는 유일한 능력입니다.';

  @override
  String get skAbilityDescJuanita =>
      '트릭을 이기면 이번 라운드에 나눠 주고 남은 카드 더미를 혼자 확인합니다.';

  @override
  String skAbilityTitle(String pirate) {
    return '$pirate의 능력';
  }

  @override
  String get skAbilityRosiePrompt => '다음 트릭을 시작할 사람을 고르세요';

  @override
  String get skAbilityMe => '나';

  @override
  String skAbilityBendtPrompt(int count) {
    return '카드 $count장을 가져왔어요. 버릴 카드 $count장을 고르세요';
  }

  @override
  String skAbilityBendtConfirm(int picked, int count) {
    return '버리기 ($picked/$count)';
  }

  @override
  String get skAbilityRascalPrompt =>
      '얼마를 걸까요? 입찰을 맞히면 건 점수를 더 받고, 못 맞히면 그만큼 잃어요.';

  @override
  String get skAbilityRascalNone => '걸지 않기';

  @override
  String skAbilityPoints(int points) {
    return '$points점';
  }

  @override
  String get skAbilityJuanitaPrompt => '이번 라운드에 나눠 주고 남은 카드예요';

  @override
  String get skAbilityConfirm => '확인';

  @override
  String skAbilityHarryPrompt(int bid) {
    return '입찰을 바꿀 수 있어요 (지금 $bid)';
  }

  @override
  String get skAbilityHarryKeep => '그대로';

  @override
  String skAbilityWaiting(String name, String pirate) {
    return '$name님이 $pirate의 능력을 쓰는 중이에요';
  }

  @override
  String skAbilityEventRosie(String name, String target, String pirate) {
    return '$name님이 $pirate의 능력으로 $target님을 다음 선으로 골랐어요';
  }

  @override
  String skAbilityEventBendt(String name, int count, String pirate) {
    return '$name님이 $pirate의 능력으로 카드 $count장을 바꿨어요';
  }

  @override
  String skAbilityEventRascal(String name, int points, String pirate) {
    return '$name님이 $pirate의 능력으로 $points점을 걸었어요';
  }

  @override
  String skAbilityEventRascalNone(String name, String pirate) {
    return '$name님은 $pirate의 능력을 썼지만 점수를 걸지 않았어요';
  }

  @override
  String skAbilityEventJuanita(String name, String pirate) {
    return '$name님이 $pirate의 능력으로 남은 카드 더미를 확인했어요';
  }

  @override
  String skAbilityEventHarry(String name, int bid, String pirate) {
    return '$name님이 $pirate의 능력으로 입찰을 바꿨어요 (→ $bid)';
  }

  @override
  String skAbilityEventHarryKeep(String name, String pirate) {
    return '$name님은 $pirate의 능력을 썼지만 입찰을 그대로 뒀어요';
  }

  @override
  String get llCountessMustPlay => '백작부인을 내야 해요';

  @override
  String get settingsSoundSection => '소리·진동';

  @override
  String get settingsSoundVolume => '효과음';

  @override
  String get settingsVibration => '진동';

  @override
  String get settingsVibrationDesc => '내 차례와 마감 직전에 진동';

  @override
  String get gameLargeTichuConfirmTitle => '라지 티츄 선언';

  @override
  String get gameLargeTichuConfirmContent =>
      '라지 티츄를 선언하시겠습니까?\n성공 시 +200점, 실패 시 -200점';

  @override
  String get shopBuyConfirmTitle => '구매 확인';

  @override
  String shopBuyConfirm(String name, int price, int gold, int after) {
    final intl.NumberFormat priceNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priceString = priceNumberFormat.format(price);
    final intl.NumberFormat goldNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String goldString = goldNumberFormat.format(gold);
    final intl.NumberFormat afterNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String afterString = afterNumberFormat.format(after);

    return '$name\n\n비용: $priceString 골드\n보유: $goldString → $afterString 골드';
  }

  @override
  String get shopBuyAction => '구매';

  @override
  String tokenShopBuyConfirm(String name, int price, int balance, int after) {
    return '$name\n\n비용: 토큰 $price개\n보유: $balance → $after개';
  }

  @override
  String get blockConfirmTitle => '차단할까요?';

  @override
  String blockConfirmBody(String name) {
    return '$name님의 채팅과 쪽지가 보이지 않게 됩니다. 설정 → 차단 목록에서 언제든 해제할 수 있어요.';
  }

  @override
  String get settingsBlockedUsers => '차단 목록';

  @override
  String get settingsBlockedEmpty => '차단한 사용자가 없어요.';

  @override
  String get loginForgotPassword => '비밀번호를 잊으셨나요?';

  @override
  String get loginForgotPasswordMail => '메일 보내기';

  @override
  String get settingsChangePassword => '비밀번호 변경';

  @override
  String get changePasswordCurrent => '현재 비밀번호';

  @override
  String get changePasswordNew => '새 비밀번호';

  @override
  String get changePasswordAgain => '새 비밀번호 확인';

  @override
  String get changePasswordTooShort => '새 비밀번호는 4글자 이상이어야 합니다';

  @override
  String get changePasswordMismatch => '새 비밀번호가 서로 다릅니다';

  @override
  String get changePasswordDone => '비밀번호를 바꿨어요';

  @override
  String get changePasswordFailed => '바꾸지 못했어요. 잠시 후 다시 시도해 주세요';

  @override
  String get recoveryIntro => '확인 후 답장 받을 이메일로 임시 비밀번호를 보내 드려요.';

  @override
  String get recoveryNickname => '닉네임';

  @override
  String get recoveryEmail => '답장 받을 이메일';

  @override
  String get recoveryMessage => '하고 싶은 말 (선택)';

  @override
  String get recoveryPrivacy =>
      '본인 확인을 위해 기기 정보, 푸시 알림 토큰, IP 주소가 함께 전송되며, 처리 후 삭제합니다.';

  @override
  String get recoverySend => '보내기';

  @override
  String get recoverySent => '접수했어요. 확인 후 이메일로 답장드릴게요.';

  @override
  String get recoveryFillAll => '아이디, 닉네임, 이메일을 정확히 적어 주세요';

  @override
  String get recoveryFailed => '보내지 못했어요. 아래 주소로 메일을 보내 주세요.';

  @override
  String get profileTabMatches => '최근 경기';

  @override
  String get profileNoRecordYet => '아직 기록이 없어요';

  @override
  String profileSeasonBadge(int points) {
    return '시즌 $points';
  }

  @override
  String get profileSeasonRanked => '이번 시즌 랭킹전';

  @override
  String profileSeasonPoints(int points) {
    return '$points점';
  }

  @override
  String get profileRankedRecord => '랭킹전 전적';

  @override
  String profileWinLoss(int wins, int losses) {
    return '$wins승 $losses패';
  }

  @override
  String get profileBlockDesc => '채팅과 쪽지가 보이지 않아요';

  @override
  String get profileUnblockDesc => '채팅과 쪽지가 다시 보여요';

  @override
  String get profileReportDesc => '운영팀이 확인해요';

  @override
  String get profileChangePhoto => '사진 바꾸기';

  @override
  String get profileChangeTitle => '칭호 바꾸기';

  @override
  String get profileManner => '매너';

  @override
  String get waitingForFriends => '친구를 기다리는 중';

  @override
  String get waitingForReady => '준비를 기다리는 중';

  @override
  String waitingForReadyCount(int ready, int total) {
    return '준비를 기다리는 중 $ready/$total';
  }

  @override
  String get waitingAllReady => '모두 준비됐어요';

  @override
  String get waitingReadyMark => '준비';

  @override
  String get waitingReadyUp => '준비하기';

  @override
  String get waitingSeatEmpty => '빈 자리';

  @override
  String get waitingSeatPartner => '파트너 자리';

  @override
  String get waitingSeatLocked => '잠김';

  @override
  String waitingSeatMe(String name) {
    return '$name (나)';
  }

  @override
  String get waitingSeatPartnerAsk => '파트너 자리에 누구를 앉힐까요';

  @override
  String get waitingTeamUs => '우리 팀';

  @override
  String get waitingTeamThem => '상대 팀';

  @override
  String get waitingRandomPartner => '파트너는 시작할 때 정해져요';

  @override
  String get waitingFillBots => '봇으로 채우기';

  @override
  String get waitingSpectatorHint => '빈 자리를 누르면 앉을 수 있어요';

  @override
  String get waitingInviteHint => '접속 중인 친구에게 보내요';

  @override
  String get waitingAddBot => '봇 넣기';

  @override
  String get waitingAddBotHint => '봇 속도를 고르세요';

  @override
  String get waitingMoveHere => '이 자리로 옮기기';

  @override
  String get waitingLockSeat => '자리 잠그기';

  @override
  String get waitingLockSeatHint => '아무도 앉지 못해요';

  @override
  String get waitingViewProfile => '프로필 보기';

  @override
  String get waitingViewProfileHint => '전적과 최근 경기';

  @override
  String get waitingKickHint => '방에서 나가게 해요';

  @override
  String get gameMenuCards => '패 보기';

  @override
  String get gameMenuSound => '소리';

  @override
  String get gameMenuRules => '규칙';

  @override
  String get lobbyWebRooms => '열린 방';
}
