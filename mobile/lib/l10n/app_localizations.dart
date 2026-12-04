import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/cat_avatar.dart';

class AppLocalizationsScope extends InheritedWidget {
  const AppLocalizationsScope({
    super.key,
    required this.localizations,
    required super.child,
  });

  final AppLocalizations localizations;

  static AppLocalizations? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AppLocalizationsScope>()
        ?.localizations;
  }

  @override
  bool updateShouldNotify(covariant AppLocalizationsScope oldWidget) {
    return oldWidget.localizations.localeCode != localizations.localeCode;
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return ['en', 'zh', 'ja', 'ko'].contains(locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(
      AppLocalizations.forCode(AppLocalizations.codeFromLocale(locale)),
    );
  }

  @override
  bool shouldReload(covariant _AppLocalizationsDelegate old) => false;
}

class AppLocalizations {
  const AppLocalizations._(this.localeCode);

  final String localeCode;

  static const AppLocalizations en = AppLocalizations._('en');
  static const AppLocalizations zhTw = AppLocalizations._('zh_TW');
  static const AppLocalizations ja = AppLocalizations._('ja');
  static const AppLocalizations ko = AppLocalizations._('ko');

  static const List<String> supportedCodes = ['en', 'zh_TW', 'ja', 'ko'];

  static const List<Locale> supportedLocales = [
    Locale('en'),
    Locale('zh', 'TW'),
    Locale('ja'),
    Locale('ko'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations forCode(String code) {
    return switch (code) {
      'zh_TW' => zhTw,
      'ja' => ja,
      'ko' => ko,
      _ => en,
    };
  }

  static Locale localeFromCode(String code) {
    return switch (code) {
      'zh_TW' => const Locale('zh', 'TW'),
      'ja' => const Locale('ja'),
      'ko' => const Locale('ko'),
      _ => const Locale('en'),
    };
  }

  static String codeFromLocale(Locale locale) {
    return switch (locale.languageCode) {
      'zh' => 'zh_TW',
      'ja' => 'ja',
      'ko' => 'ko',
      _ => 'en',
    };
  }

  static String nativeLanguageName(String code) {
    return switch (code) {
      'zh_TW' => '繁體中文',
      'ja' => '日本語',
      'ko' => '한국어',
      _ => 'English',
    };
  }

  static AppLocalizations of(BuildContext context) {
    return AppLocalizationsScope.maybeOf(context) ??
        Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        en;
  }

  String _pick(String enVal, String zhVal, String jaVal, String koVal) {
    return switch (localeCode) {
      'zh_TW' => zhVal,
      'ja' => jaVal,
      'ko' => koVal,
      _ => enVal,
    };
  }

  // Navigation
  String get navHome => _pick('Home', '首頁', 'ホーム', '홈');
  String get navTrends => _pick('Trends', '趨勢', 'トレンド', '추이');
  String get navSettings => _pick('Settings', '設定', '設定', '설정');

  // Home AppBar & Header
  String get vetPdf => _pick('Vet PDF', '獸醫報告', '獣医PDF', '수의사 PDF');
  String get checkBadge => _pick('Check', '需留意', '要確認', '확인 필요');
  String streakDays(int days) =>
      _pick('${days}d', '$days天', '$days日', '$days일');

  // Wellness Ring
  String get ratingThriving => _pick('Thriving', '活力滿分', '絶好調', '최상');
  String get ratingSteady => _pick('Steady', '穩定健康', '安定', '안정적');
  String get ratingWatch => _pick('Watch', '持續觀察', '経過観察', '관찰 필요');
  String get ratingCareNeeded =>
      _pick('Care Needed', '需要照護', '要ケア', '돌봄 필요');

  // Hero Stage
  String get allGood => _pick('All good', '狀態良好', '順調です', '이상 없음');
  String get keepWatch => _pick('Keep watch', '多加留意', '要注意', '주의 관찰');
  String get urgentCheck => _pick('Urgent check', '緊急檢查', '緊急確認', '긴급 확인');
  String get hydrationDip => _pick('Hydration dip', '飲水略減', '水分やや少なめ', '수분 섭취 감소');
  String get boxNeedsScoop =>
      _pick('Box needs a scoop', '貓砂盆待清理', '掃除をおすすめ', '모래 청소 필요');
  String get tapToPet => _pick('Tap to pet', '輕點摸摸', 'タップしてなでる', '톡 눌러 쓰다듬기');
  String get petMochiSemantics => _pick('Pet Mochi', '摸摸 Mochi', 'なでる', '쓰다듬기');

  String heroHeadline(String status, String catName) {
    return switch (status) {
      'CRITICAL' => _pick(
          '$catName needs your help right now!',
          '$catName 現在需要你的立即照護！',
          '$catName の様子を今すぐ確認してください！',
          '$catName의 상태를 지금 바로 확인해 주세요!',
        ),
      'WARNING' => _pick(
          'Hmm, $catName is drinking more lately',
          '留意一下，$catName 最近喝水變多了',
          '$catName の飲水量が最近増えています',
          '요즘 $catName의 음수량이 늘었어요',
        ),
      _ => _pick(
          '$catName is purring happily!',
          '$catName 今天心情超好、呼嚕呼嚕中！',
          '$catName はごきげんで喉を鳴らしています！',
          '$catName가 기분 좋게 골골송을 부르고 있어요!',
        ),
    };
  }

  String heroSubtitle(String status) {
    return switch (status) {
      'CRITICAL' => _pick(
          'Possible urinary blockage or straining pattern spotted — check the litter box and call a vet.',
          '偵測到疑似排尿困難或頻尿異常，請立即檢查貓砂盆並聯繫獸醫。',
          '排尿障害やいきみの兆候が見られます。トイレを確認し獣医師へご相談ください。',
          '배뇨 곤란 또는 빈뇨 징후가 감지되었습니다. 화장실을 확인하고 수의사에게 연락하세요.',
        ),
      'WARNING' => _pick(
          'Water intake & urine output climbed over the last 3 days — monitor closely and mention it to your vet.',
          '近 3 天飲水量與排尿量持續上升，請密切觀察並於回診時告知獸醫。',
          '直近3日間で飲水量と尿量が増加しています。経過を観察し獣医師へお伝えください。',
          '최근 3일간 음수량과 배뇨량이 증가했습니다. 주의 깊게 살피고 수의사에게 알려주세요.',
        ),
      _ => _pick(
          'Litter habits and daily hydration look steady and right on baseline.',
          '如廁習慣與每日飲水量都很穩定，維持在健康基準線上。',
          'トイレ習慣も毎日の水分摂取も基準値どおり安定しています。',
          '화장실 습관과 일일 수분 섭취량이 기준선에 맞춰 안정적입니다.',
        ),
    };
  }

  String purrMessage(String status, String catName) {
    return switch (status) {
      'CRITICAL' => _pick(
          'Mrrrow… please check on $catName',
          '喵嗚⋯快來看看 $catName',
          'ミャア… $catName を見てあげて',
          '야옹… $catName를 살펴봐 주세요',
        ),
      'WARNING' => _pick(
          '*nuzzles* Keep watching $catName~',
          '蹭蹭～繼續觀察 $catName 的狀況喔',
          'すりすり… $catName を見守ってね',
          '부비부비~ $catName를 계속 지켜봐 주세요',
        ),
      _ => _pick(
          'Purrrr~ $catName feels great!',
          '呼嚕嚕～ $catName 感覺棒極了！',
          'ゴロゴロ〜 $catName はとっても元気！',
          '골골골~ $catName 기분 최고예요!',
        ),
    };
  }

  // Home Errors & Empty
  String get serverUnreachable =>
      _pick('Oops! Server unreachable', '哎呀！無法連線到伺服器', 'サーバーに接続できません', '서버에 연결할 수 없습니다');
  String get tryAgain => _pick('Try Again', '重試連線', '再試行', '다시 시도');
  String get noCatsYet => _pick(
        'No cats registered yet! Add a cat or load a demo scenario in Settings.',
        '尚未建立貓咪檔案！請到「設定」新增貓咪或載入示範情境。',
        '猫プロフィールがありません。「設定」から追加またはデモを読み込んでください。',
        '등록된 고양이가 없습니다! 설정에서 고양이를 추가하거나 데모 시나리오를 불러오세요.',
      );
  String pdfOpenError(String uri) => _pick(
        'Could not open PDF URL: $uri',
        '無法開啟 PDF 網址：$uri',
        'PDFを開けませんでした: $uri',
        'PDF URL을 열 수 없습니다: $uri',
      );

  // Weight Pill
  String weightTrendText(String rawTrend) {
    return switch (rawTrend) {
      'Trending down' => _pick('Trending down', '體重下降趨勢', '減少傾向', '감소 추세'),
      'Trending up' => _pick('Trending up', '體重上升趨勢', '増加傾向', '증가 추세'),
      _ => _pick('Stable', '體重穩定', '安定', '안정적'),
    };
  }

  String weightPillSummary(double? kg, String rawTrend) {
    final autoId = _pick('Auto-ID ready', '自動識別就緒', '自動識別準備OK', '자동 인식 준비됨');
    if (kg == null) {
      final awaiting = _pick('Awaiting weigh-in', '等待量測體重', '体重測定待ち', '체중 측정 대기');
      return '$awaiting · $autoId';
    }
    return '${kg.toStringAsFixed(2)} kg · ${weightTrendText(rawTrend)} · $autoId';
  }

  // Metric Cards (Litter-Base Native)
  String get dailyVisits => _pick('Daily Visits', '每日如廁次數', '1日のトイレ回数', '일일 화장실 방문');
  String get peePerDay => _pick('Pee / Day', '每日尿尿次數', '1日のおしっこ', '일일 소변 횟수');
  String get poopPerDay => _pick('Poop / Day', '每日便便次數', '1日のうんち', '일일 대변 횟수');
  String get avgDuration => _pick('Avg Duration', '平均停留時間', '平均滞在時間', '평균 머문 시간');
  String get dailyOutput => _pick('Daily Output', '每日排泄量', '1日の排泄量', '일일 배설량');
  String get dailyWater => _pick('Daily Water', '每日飲水量', '1日の飲水量', '일일 음수량');
  String get perDay => _pick('/day', '/天', '/日', '/일');
  String get secUnit => _pick('s', '秒', '秒', '초');
  String get gramUnit => 'g';
  String get mlUnit => 'mL';
  String get onTrack => _pick('On track', '正常達標', '順調', '정상 범위');
  String vsAvg(String valWithUnit) =>
      _pick('vs $valWithUnit avg', '基準平均 $valWithUnit', '平均 $valWithUnit 比', '평균 $valWithUnit 대비');

  // Multi-Cat 1-Tap Disambiguation
  String get whoUsedLitterBox => _pick(
        'Who just used the litter box?',
        '剛剛是哪隻貓咪去上廁所？',
        '今トイレを使ったのは誰ですか？',
        '방금 화장실을 이용한 고양이는 누구인가요?',
      );
  String matchConfidence(int pct) =>
      _pick('$pct% match', '符合度 $pct%', '一致度 $pct%', '$pct% 일치');
  String assignedVisitSnackbar(String catName) => _pick(
        'Confirmed visit for $catName ✓',
        '已確認此筆為 $catName 的如廁紀錄 ✓',
        '$catName の記録として確定しました ✓',
        '$catName의 기록으로 확정되었습니다 ✓',
      );
  String assignErrorSnackbar(String err) => _pick(
        'Could not assign cat: $err',
        '無法指定貓咪：$err',
        '猫を割り当てられませんでした: $err',
        '고양이를 지정하지 못했습니다: $err',
      );

  // Waste Types & ID Methods
  String get wastePee => _pick('Pee', '尿尿', 'おしっこ', '소변');
  String get wastePoop => _pick('Poop', '便便', 'うんち', '대변');
  String get wasteBoth => _pick('Pee + Poop', '尿尿＋便便', '両方', '소변 + 대변');
  String get wasteNone => _pick('Play / No Waste', '玩耍／無排泄', '遊び・排泄なし', '놀이 / 배설 없음');

  String wasteTypeLabel(String? type) => switch (type) {
        'poop' => wastePoop,
        'both' => wasteBoth,
        'none' => wasteNone,
        _ => wastePee,
      };

  String get idWeight => _pick('Weight ID', '體重識別', '体重認識', '체중 인식');
  String get idVision => _pick('Vision AI', '影像辨識', 'カメラ認識', '비전 AI');
  String get idManual => _pick('Confirmed', '飼主確認', '確認済み', '직접 확인');

  String? idMethodLabel(String? method) => switch (method) {
        'weight' => idWeight,
        'vision' => idVision,
        'manual' => idManual,
        _ => null,
      };

  // Freshness & Sensor
  String get litterBoxFreshness =>
      _pick('Litter Box Freshness', '貓砂盆潔淨度', 'トイレの清潔度', '화장실 청결도');
  String get sensorOnline => _pick('Sensor Online', '感測器在線', 'センサー接続中', '센서 온라인');
  String sensorOnlineBattery(int pct) =>
      _pick('Sensor Online · $pct%', '感測器在線 · $pct%', 'センサー接続中 · $pct%', '센서 온라인 · $pct%');
  String get pairSensor => _pick('Pair Sensor', '配對感測器', 'センサーを接続', '센서 페어링');
  String get cleanSparkle => _pick('Clean! ✨', '潔淨清新！✨', 'ピカピカ！✨', '깨끗해요! ✨');
  String freshnessSummary(int score, int visits, int humidity) {
    final visitWord = visits == 1 ? 'visit' : 'visits';
    return _pick(
      'Freshness $score% · $visits $visitWord since scoop · Humidity $humidity%',
      '潔淨度 $score% · 距上次鏟砂 $visits 次如廁 · 濕度 $humidity%',
      '清潔度 $score% · 掃除後 $visits 回使用 · 湿度 $humidity%',
      '청결도 $score% · 청소 후 $visits회 사용 · 습도 $humidity%',
    );
  }

  String get iScooped => _pick('I Scooped!', '我鏟砂了！', '掃除しました！', '모래 청소 완료!');
  String get recordingScoop =>
      _pick('Recording Scoop…', '正在記錄鏟砂…', '記録中…', '기록 중…');
  String get scoopSuccessSnackbar => _pick(
        'Box scooped! Freshness reset to 98% ✨',
        '已完成鏟砂！貓砂盆潔淨度已重置為 98% ✨',
        'お掃除完了！清潔度が98%にリセットされました ✨',
        '모래 청소 완료! 청결도가 98%로 초기화되었어요 ✨',
      );
  String scoopErrorSnackbar(String err) => _pick(
        'Could not record scoop: $err',
        '無法記錄鏟砂：$err',
        '掃除を記録できませんでした: $err',
        '청소를 기록하지 못했습니다: $err',
      );

  // Daily Care Quests
  String get dailyCareQuests =>
      _pick('Daily Care Quests', '每日照護任務', 'デイリーケア', '일일 돌봄 퀘스트');
  String careStreak(String catName, int days) => _pick(
        '$catName · ${days}d care streak',
        '$catName · 連續照護 $days 天',
        '$catName · $days日連続ケア中',
        '$catName · $days일 연속 돌봄 중',
      );
  String questsDoneToday(int done, int total, bool allDone) {
    final suffix = allDone ? ' ✨' : '';
    return _pick(
      '$done/$total done today$suffix',
      '今日完成 $done/$total$suffix',
      '本日 $done/$total 完了$suffix',
      '오늘 $done/$total 완료$suffix',
    );
  }

  String get questScoop =>
      _pick('Scoop litter box', '清理貓砂盆', 'トイレの掃除をする', '고양이 화장실 청소하기');
  String get questWater =>
      _pick('Refresh water bowl', '更換新鮮飲水', '飲み水を新しくする', '물그릇 새 물로 갈아주기');
  String get questMood => _pick(
      'Quick coat & mood check', '毛髮與精神快速檢查', '毛並みと元気をチェック', '털 상태 및 기분 체크하기');
  String get syncedBadge => _pick('Synced', '已同步', '連携済み', '동기화됨');

  // Alerts
  String get whatToDoNow => _pick('What to do now', '建議處理步驟', '今すぐできること', '지금 할 일');
  String get gotItAcknowledge =>
      _pick('Got it — Acknowledge', '我知道了 — 確認警示', '確認しました', '확인했어요');
  String get saving => _pick('Saving…', '儲存中…', '保存中…', '저장 중…');

  // Diagnostics Sheet
  String get esp32Diagnostics =>
      _pick('ESP32 Sensor Diagnostics', 'ESP32 感測器診斷', 'ESP32 センサー診断', 'ESP32 센서 진단');
  String nodeOnline(String id) =>
      _pick('Node $id · Online', '節點 $id · 在線', 'ノード $id · オンライン', '노드 $id · 온라인');
  String get deviceIdLabel => _pick('Device ID', '裝置 ID', 'デバイスID', '기기 ID');
  String get batteryLabel => _pick('Battery', '電池電量', 'バッテリー', '배터리');
  String get wifiSignalLabel =>
      _pick('Wi-Fi Signal (RSSI)', 'Wi-Fi 訊號 (RSSI)', 'Wi-Fi 感度 (RSSI)', 'Wi-Fi 신호 (RSSI)');
  String get firmwareLabel => _pick('Firmware', '韌體版本', 'ファームウェア', '펌웨어');
  String get loadCellLabel => _pick('HX711 Load Cell', 'HX711 稱重模組', 'HX711 ロードセル', 'HX711 로드셀');
  String get loadCellStatus => _pick(
        'Calibrated · Auto-tare OK',
        '已校準 · 自動歸零正常',
        '校正済み · 自動ゼロ点OK',
        '보정됨 · 자동 영점 정상',
      );
  String get heartbeats30d =>
      _pick('Heartbeats (30D)', '心跳回報 (30天)', 'ハートビート (30日)', '하트비트 (30일)');
  String loggedCount(int n) => _pick('$n logged', '已記錄 $n 筆', '$n 件記録', '$n회 기록됨');
  String get lastSyncLabel => _pick('Last Sync', '最後同步', '最終同期', '마지막 동기화');
  String get awaitingSync => _pick('Awaiting sync', '等待同步', '同期待ち', '동기화 대기');
  String get justNow => _pick('Just now', '剛剛', 'たった今', '방금 전');
  String minsAgo(int m) => _pick('${m}m ago', '$m 分鐘前', '$m分前', '$m분 전');
  String hoursAgo(int h) => _pick('${h}h ago', '$h 小時前', '$h時間前', '$h시간 전');
  String daysAgo(int d) => _pick('${d}d ago', '$d 天前', '$d日前', '$d일 전');

  // Trends Screen & Expanded Modal
  String catTrends(String name) =>
      _pick('$name Trends', '$name 健康趨勢', '$name のトレンド', '$name 건강 추이');
  String get selectCatForTrends => _pick(
        'Select or load a cat profile to view trends.',
        '請先選擇或載入貓咪檔案以查看健康趨勢。',
        'トレンドを表示するには猫を選択してください。',
        '추이를 보려면 고양이 프로필을 선택하거나 불러오세요.',
      );
  String get dailyLitterVisits =>
      _pick('Daily Litter Visits', '每日如廁次數', '1日のトイレ回数', '일일 화장실 방문');
  String get peeVsPoopTitle =>
      _pick('Pee vs. Poop Breakdown', '每日尿尿與便便分佈', 'おしっこ・うんち内訳', '소변 / 대변 횟수 추이');
  String get dailyOutputTitle =>
      _pick('Daily Output (g)', '每日排泄重量 (g)', '1日の排泄量 (g)', '일일 배설량 (g)');
  String get phase2WaterNote => _pick(
        'Optional Phase 2 water sensor',
        'Phase 2 飲水感測器選配數據',
        'Phase 2 飲水センサー（任意）',
        'Phase 2 음수 센서(선택)',
      );
  String dashedBaseline(String val) => _pick(
        'Dashed line = 7-day baseline ($val/day)',
        '虛線 = 7 日基準線 ($val 次/天)',
        '破線 = 7日間平均 ($val 回/日)',
        '점선 = 7일 기준선 ($val회/일)',
      );
  String get typical => _pick('Typical', '正常值', '通常', '보통');
  String get today => _pick('Today', '今天', '今日', '오늘');
  String get outlier => _pick('Outlier', '偏高/異常', '外れ値', '이상치');
  String get noDailyVisitData =>
      _pick('No daily visit data yet.', '尚無每日如廁數據。', 'トイレ回数データがありません。', '아직 일일 방문 데이터가 없습니다.');
  String get outputAndWaterIntake =>
      _pick('Output & Water Intake', '排尿量與飲水量', '排泄量と飲水量', '배뇨량 및 음수량');
  String get waterMl => _pick('Water (mL)', '飲水 (mL)', '飲水 (mL)', '음수량 (mL)');
  String get outputG => _pick('Output (g)', '排尿 (g)', '排泄 (g)', '배뇨량 (g)');
  String get noHydrationData => _pick(
        'No hydration or output data yet.',
        '尚無飲水或排尿數據。',
        '水分・排泄データがありません。',
        '아직 수분 또는 배뇨 데이터가 없습니다.',
      );
  String get hourlyActivityTitle =>
      _pick('24-Hour Activity Rhythm', '24 小時作息節律', '24時間活動リズム', '24시간 활동 리듬');
  String get awaitingLitterTimestamps =>
      _pick('Awaiting litter visit timestamps', '等待如廁時間紀錄', 'トイレ記録待ち', '방문 시간 기록 대기 중');
  String elevatedNightActivity(int pct) => _pick(
        'Elevated late-night activity ($pct% overnight)',
        '夜間活動偏高（夜間佔 $pct%）',
        '深夜の活動が多めです（夜間 $pct%）',
        '야간 활동 증가 (야간 비율 $pct%)',
      );
  String get dayVsNightRhythm => _pick(
        'Daytime vs. overnight litter rhythm',
        '日間與夜間如廁時段分布',
        '日中と夜間のトイレリズム',
        '주간 대비 야간 화장실 이용 리듬',
      );
  String get dayRange => _pick('Day (6a–10p)', '日間 (6a–10p)', '日中 (6時–22時)', '주간 (6a–10p)');
  String get nightRange => _pick('Night (10p–6a)', '夜間 (10p–6a)', '夜間 (22時–6時)', '야간 (10p–6a)');
  String get nightSpike => _pick('Night spike', '夜間偏多', '夜間急増', '야간 급증');
  String get noLitterVisitsWindow => _pick(
        'No litter visits logged in this window yet',
        '此時段尚無如廁紀錄',
        'この期間のトイレ記録はありません',
        '이 기간에 기록된 화장실 방문이 없습니다',
      );
  String get bodyWeightTrend =>
      _pick('Body Weight Trend', '體重變化趨勢', '体重の推移', '체중 변화 추이');
  String get smartScaleWeighIns =>
      _pick('Smart scale weigh-ins (kg)', '智慧體重計量測 (kg)', 'スマート体重計測 (kg)', '스마트 체중 측정 (kg)');
  String get noWeightData => _pick(
        'No body weight readings recorded yet.',
        '尚無體重量測紀錄。',
        '体重データがありません。',
        '아직 기록된 체중 데이터가 없습니다.',
      );
  String get recentActivity =>
      _pick('Recent Activity', '近期健康動態', '最近のアクティビティ', '최근 활동');
  String eventsCount(int n) =>
      _pick('$n events', '$n 筆紀錄', '$n 件', '$n건');
  String get noActivityLast30d => _pick(
        'No litter or water activity recorded in the last 30 days.',
        '過去 30 天尚無如廁或飲水紀錄。',
        '過去30日間のトイレ・飲水記録はありません。',
        '최근 30일간 기록된 화장실/음수 활동이 없습니다.',
      );
  String get yesterday => _pick('Yesterday', '昨天', '昨日', '어제');
  String get litterVisitLabel => _pick('Litter Visit', '如廁紀錄', 'トイレ使用', '화장실 방문');
  String get waterIntakeLabel => _pick('Water Intake', '飲水紀錄', '水分摂取', '음수 기록');
  String get expandChart => _pick('Expand chart', '展開全螢幕圖表', 'グラフを拡大', '차트 확대');
  String get closeLabel => _pick('Close', '關閉', '閉じる', '닫기');
  String get statMin => _pick('Min', '最小值', '最小', '최소');
  String get statAverage => _pick('Average', '平均值', '平均', '평균');
  String get statMax => _pick('Max', '最大值', '最大', '최대');
  String get statBaseline7d => _pick('7-Day Baseline', '7 日基準', '7日間基準', '7일 기준선');
  String visitsTooltip(int count) =>
      _pick('$count visits', '$count 次如廁', '$count 回', '$count회');
  String get waterPrefix => _pick('Water', '飲水', '飲水', '음수');
  String get outputPrefix => _pick('Output', '排尿', '排泄', '배뇨');

  // Settings Screen
  String get myCatsAndAvatars =>
      _pick('My Cats & Avatars', '我的貓咪與造型', 'うちの猫＆アバター', '내 고양이 및 아바타');
  String get addCat => _pick('Add Cat', '新增貓咪', '猫を追加', '고양이 추가');
  String get hideForm => _pick('Hide Form', '收合表單', '閉じる', '양식 닫기');
  String catProfileTitle(String name) =>
      _pick('$name’s Profile', '$name 的檔案', '$name のプロフィール', '$name의 프로필');
  String get catProfileSubtitle => _pick(
        'Customize coat, eyes, and accessories or replay onboarding.',
        '自訂毛色、瞳色與飾品，或重新執行初始導覽。',
        '毛色・瞳・アクセサリーのカスタムや初期設定のやり直しができます。',
        '털 색상, 눈 색깔, 액세서리를 꾸미거나 초기 설정을 다시 진행할 수 있어요.',
      );
  String get editAvatar => _pick('Edit Avatar', '編輯造型', 'アバター編集', '아바타 편집');
  String get replaySetup => _pick('Replay Setup', '重設導覽', '初期設定へ', '설정 다시 보기');
  String customizeCat(String name) =>
      _pick('Customize $name', '自訂 $name 的造型', '$name をカスタマイズ', '$name 꾸미기');
  String get saveAvatar => _pick('Save Avatar', '儲存造型', 'アバターを保存', '아바타 저장');
  String get addCatProfile =>
      _pick('Add Cat Profile', '新增貓咪檔案', '猫プロフィールを追加', '고양이 프로필 추가');
  String get catNameRequired => _pick('Cat Name *', '貓咪名字 *', '猫の名前 *', '고양이 이름 *');
  String get enterCatNameError => _pick(
        'Please enter a cat name',
        '請輸入貓咪名字',
        '猫の名前を入力してください',
        '고양이 이름을 입력해 주세요',
      );
  String get breedLabel => _pick('Breed', '品種', '猫種', '품종');
  String get ageYrsLabel => _pick('Age (yrs)', '年齡（歲）', '年齢（歳）', '나이 (세)');
  String get baselineWeightGLabel =>
      _pick('Baseline Weight (g)', '基準體重 (g)', '基準体重 (g)', '기준 체중 (g)');
  String get medicalNotesLabel =>
      _pick('Medical Notes', '醫療備註', '健康メモ', '건강 메모');
  String get saveCatProfile =>
      _pick('Save Cat Profile', '儲存貓咪檔案', 'プロフィールを保存', '고양이 프로필 저장');
  String addedCatSnackbar(String name, String id) => _pick(
        'Added $name ($id)',
        '已新增 $name ($id)',
        '$name を追加しました ($id)',
        '$name 추가됨 ($id)',
      );

  // Notifications Settings
  String get notificationsTitle =>
      _pick('Notifications', '通知設定', '通知設定', '알림 설정');
  String get notificationsSubtitle => _pick(
        'Control local push notification banners on this device.',
        '控制此裝置上的健康與動態推播橫幅通知。',
        'この端末のプッシュ通知バナーを管理します。',
        '이 기기의 로컬 푸시 알림 배너를 설정합니다.',
      );
  String get healthDangerAlerts => _pick(
        'Health Danger Alerts (FLUTD / CKD)',
        '健康危險警示（FLUTD / CKD）',
        '健康アラート（FLUTD / CKD）',
        '건강 위험 알림 (FLUTD / CKD)',
      );
  String get healthDangerAlertsSub => _pick(
        'High-priority banner on WARNING or CRITICAL alerts',
        '偵測到 WARNING 或 CRITICAL 異常時顯示高優先通知',
        'WARNING / CRITICAL アラート時に緊急通知を表示',
        'WARNING 또는 CRITICAL 경고 시 우선 알림 표시',
      );
  String get petActivityUpdates => _pick(
        'Pet Activity Updates (Litter & Water)',
        '寵物日常動態通知（如廁與飲水）',
        'アクティビティ通知（トイレ・飲水）',
        '반려묘 활동 알림 (화장실 및 음수)',
      );
  String petActivityUpdatesSub(String catName) => _pick(
        'Notify when $catName completes a litter visit or drinks water',
        '當 $catName 完成如廁或喝水時發送通知',
        '$catName がトイレまたは飲水したときに通知',
        '$catName가 화장실을 이용하거나 물을 마실 때 알림',
      );
  String get hapticFeedbackTitle =>
      _pick('Haptic Feedback', '觸覺震動回饋', '触覚フィードバック', '햅틱 진동 피드백');
  String get hapticFeedbackSub => _pick(
        'Subtle vibrations for tabs, charts, and actions',
        '切換分頁、長按圖表與操作時的細微震動回饋',
        'タブ切替やグラフの長押し時の繊細な振動',
        '탭 전환, 차트 길게 누르기 및 동작 시 미세한 진동',
      );

  // Language Settings
  String get languageTitle => _pick('Language', '語言', '言語', '언어');
  String get languageSubtitle => _pick(
        'Switch the app display language immediately.',
        '即時切換整個應用程式的顯示語言。',
        'アプリの表示言語をすぐに切り替えます。',
        '앱 표시 언어를 즉시 변경합니다.',
      );

  // Smart Litter Box
  String get smartLitterBox =>
      _pick('Smart Litter Box', '智慧貓砂盆', 'スマートトイレ', '스마트 화장실');
  String get onlineBadge => _pick('Online', '在線中', 'オンライン', '온라인');
  String get notPairedBadge => _pick('Not paired', '未配對', '未接続', '미연결');
  String sensorConnectedSub(String catName) => _pick(
        'Connected to $catName · Monitoring visits, weight & freshness.',
        '已連結 $catName · 即時監測如廁、體重與貓砂潔淨度。',
        '$catName と連携中 · トイレ回数・体重・清潔度を計測中。',
        '$catName와 연결됨 · 방문, 체중 및 청결도를 모니터링 중입니다.',
      );
  String sensorUnpairedSub(String catName) => _pick(
        'Connect your smart litter box to track $catName automatically.',
        '配對智慧貓砂盆即可自動追蹤 $catName 的健康數據。',
        'スマートトイレを接続して $catName の健康データを自動記録します。',
        '스마트 화장실을 연결하여 $catName를 자동으로 추적하세요.',
      );
  String get deviceDetails => _pick('Device Details', '裝置詳細資訊', 'デバイス詳細', '기기 세부 정보');
  String deviceDetailsPairedSub(String id) => _pick(
        'Hardware specs, firmware & pairing ($id)',
        '硬體規格、韌體與配對資訊 ($id)',
        'ハードウェア仕様・ファームウェア・ペアリング ($id)',
        '하드웨어 사양, 펌웨어 및 페어링 ($id)',
      );
  String get deviceDetailsUnpairedSub => _pick(
        'Pair device ID & hardware configuration',
        '配對裝置 ID 與硬體設定',
        'デバイスIDのペアリングとハードウェア設定',
        '기기 ID 페어링 및 하드웨어 구성',
      );
  String get controllerLabel => _pick('Controller', '微控制器', 'コントローラー', '컨트롤러');
  String get sensorsLabel => _pick('Sensors', '感測模組', 'センサー', '센서');
  String get batteryWifiLabel =>
      _pick('Battery & Wi-Fi', '電量與 Wi-Fi', 'バッテリー＆Wi-Fi', '배터리 및 Wi-Fi');
  String get pairSensorBtn => _pick('Pair Sensor', '配對感測器', 'センサーを接続', '센서 페어링');
  String get pairing => _pick('Pairing…', '配對中…', '接続中…', '연결 중…');

  // Pitch & Developer Tools
  String get pitchDevTools =>
      _pick('Pitch & Developer Tools', '簡報示範與開發者工具', 'デモ＆開発者ツール', '발표 데모 및 개발자 도구');
  String get pitchDevToolsSub => _pick(
        'Demo scenarios, live telemetry, heartbeat logs & server URL',
        '示範情境切換、即時模擬遙測、心跳紀錄與伺服器網址',
        'デモシナリオ、リアルタイム送信、ハートビート、サーバーURL',
        '데모 시나리오, 실시간 텔레메트리, 하트비트 로그 및 서버 URL',
      );
  String get livePitchDemoMode =>
      _pick('Live Pitch Demo Mode', '即時簡報示範模式', 'ライブデモモード', '라이브 발표 데모 모드');
  String get livePitchDemoSub => _pick(
        'Load 30-day synthetic telemetry for Mochi and evaluate live backend anomaly rules.',
        '載入 Mochi 的 30 天模擬遙測數據，並即時執行後端異常偵測規則。',
        'Mochiの30日間の擬似データを読み込み、異常検知ルールを実行します。',
        'Mochi의 30일 가상 데이터를 불러와 실시간 이상 감지 규칙을 평가합니다.',
      );
  String get healthyBaseline =>
      _pick('Healthy Baseline', '健康基準線', '健康ベースライン', '정상 기준선');
  String get healthyBaselineSub => _pick(
        '2–4 visits/day · stable hydration',
        '每日 2–4 次如廁 · 飲水穩定',
        '1日2〜4回・安定した水分摂取',
        '일일 2–4회 방문 · 안정적인 수분 섭취',
      );
  String get flutdRisk =>
      _pick('FLUTD Obstruction Risk', 'FLUTD 尿路阻塞風險', 'FLUTD 尿路閉塞リスク', 'FLUTD 요로 폐색 위험');
  String get flutdRiskSub => _pick(
        'Straining spike + 20h blockage gap',
        '頻尿異常暴增 + 20 小時無排尿空窗',
        '頻尿スパイク + 20時間の排尿停止',
        '빈뇨 급증 + 20시간 배뇨 공백',
      );
  String get ckdTrend =>
      _pick('CKD Hydration Trend', 'CKD 慢性腎病趨勢', 'CKD 多飲多尿トレンド', 'CKD 음수/배뇨 증가 추이');
  String get ckdTrendSub => _pick(
        '+35–45% water intake & urine output climb',
        '飲水量與排尿量上升 +35–45%',
        '飲水量・尿量が35〜45%増加',
        '음수량 및 배뇨량 +35–45% 증가',
      );
  String get liveSensorTriggers =>
      _pick('Live Sensor Triggers', '即時感測器觸發模擬', 'ライブイベント送信', '실시간 센서 트리거');
  String get simulateLitterVisit =>
      _pick('Simulate Litter Visit', '模擬如廁事件', 'トイレ使用を送信', '화장실 방문 시뮬레이션');
  String get simulateWaterDrink =>
      _pick('Simulate Water Drink', '模擬飲水事件', '飲水を送信', '음수 시뮬레이션');
  String get simulateAmbiguousVisit => _pick(
        'Simulate 2-Cat Ambiguous Visit',
        '模擬雙貓模糊識別事件',
        '2匹の識別あいまいイベントを送信',
        '다묘 모호 방문 시뮬레이션',
      );
  String get simulateAmbiguousVisitSub => _pick(
        'Triggers 1-tap disambiguation card on Home',
        '在首頁觸發單鍵雙貓身分確認卡片',
        'ホームに1タップ確認カードを表示',
        '홈 화면에 1탭 고양이 확인 카드를 표시합니다',
      );
  String get ambiguousVisitCreatedSnackbar => _pick(
        'Simulated ambiguous visit! Check Home to confirm who went.',
        '已模擬雙貓模糊事件！請回首頁單鍵確認是哪隻貓咪。',
        'あいまいなトイレ記録を送信しました。ホームで確認してください。',
        '모호한 방문이 생성되었습니다! 홈에서 고양이를 확인해 주세요.',
      );
  String get sensorHeartbeatLogs =>
      _pick('Sensor Heartbeat Logs', '感測器心跳紀錄', 'センサーハートビート履歴', '센서 하트비트 로그');
  String get noHeartbeatsYet => _pick(
        'No sensor heartbeats recorded yet.',
        '尚未收到感測器心跳紀錄。',
        'ハートビート履歴はまだありません。',
        '아직 기록된 센서 하트비트가 없습니다.',
      );
  String get serverConnection =>
      _pick('Server Connection', '伺服器連線設定', 'サーバー接続', '서버 연결');
  String get serverConnectionHint => _pick(
        'Use 127.0.0.1:8000 (iOS Simulator), 10.0.2.2:8000 (Android Emulator), or http://<mac-lan-ip>:8000 on a physical phone.',
        'iOS 模擬器請用 127.0.0.1:8000、Android 模擬器請用 10.0.2.2:8000，實體手機請輸入 http://<電腦區域IP>:8000。',
        'iOSシミュレータは 127.0.0.1:8000、Androidは 10.0.2.2:8000、実機は http://<LAN IP>:8000 を使用してください。',
        'iOS 시뮬레이터는 127.0.0.1:8000, Android 에뮬레이터는 10.0.2.2:8000, 실기기는 http://<LAN-IP>:8000을 사용하세요.',
      );
  String get backendBaseUrl =>
      _pick('Backend Base URL', '後端伺服器網址', 'バックエンドURL', '백엔드 기본 URL');
  String get testConnection =>
      _pick('Test Connection', '測試連線', '接続テスト', '연결 테스트');
  String get testing => _pick('Testing…', '測試中…', 'テスト中…', '테스트 중…');
  String get saveUrl => _pick('Save URL', '儲存網址', 'URLを保存', 'URL 저장');
  String get resetDefault =>
      _pick('Reset Default', '重設預設值', 'デフォルトに戻す', '기본값으로 재설정');

  // Onboarding & Avatar Customizer
  String get skipToDemo => _pick('Skip to Demo', '跳過並體驗示範', 'デモへスキップ', '데모로 건너뛰기');
  String get backTooltip => _pick('Back', '返回', '戻る', '뒤로');
  String get onboardingTitle => _pick(
        'Meet your cat & customize avatar',
        '認識你的貓咪並打造專屬造型',
        '愛猫のプロフィール＆アバター設定',
        '고양이를 등록하고 아바타를 꾸며보세요',
      );
  String get onboardingSubtitle => _pick(
        'Design your cat’s avatar and add their baseline health info.',
        '挑選毛色與配件，並填寫貓咪的基礎健康資訊。',
        '見た目を選んで基本的な健康情報を登録しましょう。',
        '고양이의 아바타를 만들고 기본 건강 정보를 입력하세요.',
      );
  String get avatarPreview => _pick('Avatar Preview', '造型預覽', 'アバタープレビュー', '아바타 미리보기');
  String get randomize => _pick('Randomize', '隨機搭配', 'ランダム', '랜덤');
  String get coatColor => _pick('Coat Color', '毛色', '毛色', '털 색상');
  String get patternLabel => _pick('Pattern', '花紋', '模様', '무늬');
  String get eyeColor => _pick('Eye Color', '瞳色', '瞳の色', '눈 색상');
  String get accessoryLabel => _pick('Accessory', '飾品', 'アクセサリー', '액세서리');

  String coatLabel(CatCoat coat) => switch (coat) {
        CatCoat.orange => _pick('Orange', '橘貓', '茶トラ', '치즈'),
        CatCoat.cream => _pick('Cream', '奶油色', 'クリーム', '크림'),
        CatCoat.tuxedo => _pick('Tuxedo', '賓士貓', 'ハチワレ', '턱시도'),
        CatCoat.calico => _pick('Calico', '三花貓', '三毛', '삼색이'),
        CatCoat.russianBlue => _pick('Slate Blue', '藍貓', 'ロシアンブルー', '러시안 블루'),
        CatCoat.snow => _pick('Snow', '白貓', 'シロ', '스노우'),
      };

  String patternName(CatPattern p) => switch (p) {
        CatPattern.tabby => _pick('Tabby', '虎斑', 'トラ柄', '태비'),
        CatPattern.solid => _pick('Solid', '純色', '単色', '단색'),
        CatPattern.bicolor => _pick('Bicolor', '雙色', 'バイカラー', '바이컬러'),
        CatPattern.spotted => _pick('Spotted', '斑點', 'スポット', '점박이'),
      };

  String eyeColorName(CatEyeColor e) => switch (e) {
        CatEyeColor.amber => _pick('Amber', '琥珀', 'アンバー', '호박색'),
        CatEyeColor.emerald => _pick('Emerald', '翡翠綠', 'エメラルド', '에메랄드'),
        CatEyeColor.skyBlue => _pick('Sky Blue', '天藍', 'スカイブルー', '스카이 블루'),
        CatEyeColor.hazel => _pick('Hazel', '榛果褐', 'ヘーゼル', '헤이즐'),
      };

  String accessoryName(CatAccessory a) => switch (a) {
        CatAccessory.none => _pick('None', '無', 'なし', '없음'),
        CatAccessory.bellCollar => _pick('Bell Collar', '鈴鐺項圈', '鈴の首輪', '방울 목걸이'),
        CatAccessory.bowTie => _pick('Bow Tie', '蝴蝶結', '蝶ネクタイ', '나비넥타이'),
        CatAccessory.crown => _pick('Crown', '小皇冠', '王冠', '왕관'),
        CatAccessory.bandana => _pick('Bandana', '小領巾', 'バンダナ', '반다나'),
      };

  String get catNameHint => _pick('e.g. Mochi or Yuzu', '例如 Mochi 或 柚子', '例: モチ・ユズ', '예: 모찌 또는 유자');
  String get enterYourCatNameError => _pick(
        'Please enter your cat’s name',
        '請輸入你家貓咪的名字',
        '猫の名前を入力してください',
        '고양이 이름을 입력해 주세요',
      );
  String get weightKgLabel => _pick('Weight (kg)', '體重 (kg)', '体重 (kg)', '체중 (kg)');
  String get breedOptionalLabel =>
      _pick('Breed (optional)', '品種（選填）', '猫種（任意）', '품종 (선택)');
  String get quickNotesLabel => _pick('Quick Notes', '快速備註', 'クイックメモ', '빠른 메모');
  List<String> get quickNotesList => [
        _pick('Indoor only', '純室內貓', '完全室内飼い', '실내 묘'),
        _pick('Senior 7+', '7 歲以上熟齡貓', 'シニア 7歳以上', '노령묘 7세+'),
        _pick('Past urinary issue', '曾有泌尿道病史', '泌尿器の既往歴あり', '비뇨기 질환 이력'),
        _pick('Multi-cat home', '多貓家庭', '多頭飼い', '다묘 가정'),
      ];
  String get addAnotherCat =>
      _pick('+ Add Another Cat', '+ 再新增一隻貓咪', '+ もう1匹追加', '+ 고양이 더 추가하기');
  String get continueBtn => _pick('Continue', '下一步', '次へ', '계속하기');
  String get allSetTitle => _pick("You're all set!", '全部設定完成！', '準備完了です！', '모두 준비되었어요!');
  String allSetSubtitle(String name) => _pick(
        '$name is ready for urinary & hydration tracking.',
        '$name 已準備好開始追蹤泌尿道與飲水健康！',
        '$name の泌尿器・飲水モニタリングの準備が整いました。',
        '$name의 배뇨 및 수분 섭취 모니터링이 준비되었습니다.',
      );
  String get registeredCats => _pick('Registered Cat(s)', '已建立的貓咪', '登録済みの猫', '등록된 고양이');
  String get healthAlertsShort =>
      _pick('Health Danger Alerts', '健康危險警示', '健康アラート', '건강 위험 알림');
  String get healthAlertsShortSub => _pick(
        'Instant banners for FLUTD or CKD warnings',
        '發生 FLUTD 或 CKD 異常時即時推播提醒',
        'FLUTD・CKDの兆候を即時通知',
        'FLUTD 또는 CKD 경고 시 즉시 배너 알림',
      );
  String get dailyActivityShort =>
      _pick('Daily Activity Updates', '日常活動推播', '日々の活動通知', '일일 활동 알림');
  String get dailyActivityShortSub => _pick(
        'Notifications when litter or water events arrive',
        '偵測到如廁或飲水事件時主動通知',
        'トイレや飲水イベントをリアルタイム通知',
        '화장실 또는 음수 이벤트가 도착하면 알림',
      );
  String get startMonitoring =>
      _pick('Start Monitoring', '開始健康守護', 'モニタリング開始', '모니터링 시작');

  // Local Notifications
  String notifUrgentTitle(String catName) => _pick(
        'Urgent: $catName — FLUTD Risk',
        '緊急：$catName — FLUTD 阻塞風險',
        '緊急: $catName — FLUTD リスク',
        '긴급: $catName — FLUTD 위험',
      );
  String notifWatchTitle(String catName) => _pick(
        'Watch: $catName — CKD Trend',
        '注意：$catName — CKD 多飲多尿趨勢',
        '注意: $catName — CKD 傾向',
        '주의: $catName — CKD 추이',
      );
  String notifLitterTitle(String catName) => _pick(
        '$catName used the litter box',
        '$catName 剛使用完貓砂盆',
        '$catName がトイレを使いました',
        '$catName가 화장실을 이용했어요',
      );
  String notifLitterBody(int durSec, String outputG) => _pick(
        'Duration: ${durSec}s · Output: ${outputG}g',
        '停留：$durSec秒 · 排泄：${outputG}g',
        '滞在時間: $durSec秒 · 排泄量: ${outputG}g',
        '머문 시간: $durSec초 · 배뇨량: ${outputG}g',
      );
  String notifWaterTitle(String catName) => _pick(
        '$catName drank water',
        '$catName 剛喝了水',
        '$catName が水を飲みました',
        '$catName가 물을 마셨어요',
      );
  String notifWaterBody(String waterMl) => _pick(
        '$waterMl mL recorded',
        '本次飲水 $waterMl mL',
        '$waterMl mL を記録しました',
        '$waterMl mL 기록됨',
      );
}
