/// Built-in offline multilingual patent term fallback dictionary covering
/// `zh`, `ja`, `ko`, `de`, `fr`, and `es` (complementing [GlossaryTranslator]
/// for `ru`<->`en`).
class MultilingualPatentTerms {
  const MultilingualPatentTerms();

  static const List<String> supportedLanguages = <String>[
    'en',
    'ru',
    'zh',
    'ja',
    'ko',
    'de',
    'fr',
    'es',
  ];

  /// Maps lowercase English patent terms to native equivalents in
  /// `de`, `fr`, `es`, `zh`, `ja`, and `ko`.
  static const Map<String, Map<String, String>> _enToLang =
      <String, Map<String, String>>{
    'battery': <String, String>{
      'de': 'Batterie',
      'fr': 'batterie',
      'es': 'batería',
      'zh': '电池',
      'ja': '電池',
      'ko': '배터리',
    },
    'accumulator': <String, String>{
      'de': 'Akkumulator',
      'fr': 'accumulateur',
      'es': 'acumulador',
      'zh': '蓄电池',
      'ja': '蓄電池',
      'ko': '축전지',
    },
    'lithium': <String, String>{
      'de': 'Lithium',
      'fr': 'lithium',
      'es': 'litio',
      'zh': '锂',
      'ja': 'リチウム',
      'ko': '리튬',
    },
    'ion': <String, String>{
      'de': 'Ionen',
      'fr': 'ion',
      'es': 'ion',
      'zh': '离子',
      'ja': 'イオン',
      'ko': '이온',
    },
    'solid': <String, String>{
      'de': 'Festkörper',
      'fr': 'solide',
      'es': 'sólido',
      'zh': '固态',
      'ja': '固体',
      'ko': '고체',
    },
    'electrolyte': <String, String>{
      'de': 'Elektrolyt',
      'fr': 'électrolyte',
      'es': 'electrolito',
      'zh': '电解质',
      'ja': '電解質',
      'ko': '전해질',
    },
    'electrode': <String, String>{
      'de': 'Elektrode',
      'fr': 'électrode',
      'es': 'electrodo',
      'zh': '电极',
      'ja': '電極',
      'ko': '전극',
    },
    'cathode': <String, String>{
      'de': 'Kathode',
      'fr': 'cathode',
      'es': 'cátodo',
      'zh': '阴极',
      'ja': '正極',
      'ko': '양극',
    },
    'anode': <String, String>{
      'de': 'Anode',
      'fr': 'anode',
      'es': 'ánodo',
      'zh': '阳极',
      'ja': '負極',
      'ko': '음극',
    },
    'separator': <String, String>{
      'de': 'Separator',
      'fr': 'séparateur',
      'es': 'separador',
      'zh': '隔膜',
      'ja': 'セパレータ',
      'ko': '분리막',
    },
    'sulfide': <String, String>{
      'de': 'Sulfid',
      'fr': 'sulfure',
      'es': 'sulfuro',
      'zh': '硫化物',
      'ja': '硫化物',
      'ko': '황화물',
    },
    'membrane': <String, String>{
      'de': 'Membran',
      'fr': 'membrane',
      'es': 'membrana',
      'zh': '膜',
      'ja': '膜',
      'ko': '막',
    },
    'catalyst': <String, String>{
      'de': 'Katalysator',
      'fr': 'catalyseur',
      'es': 'catalizador',
      'zh': '催化剂',
      'ja': '触媒',
      'ko': '촉매',
    },
    'polymer': <String, String>{
      'de': 'Polymer',
      'fr': 'polymère',
      'es': 'polímero',
      'zh': '聚合物',
      'ja': 'ポリマー',
      'ko': '고분자',
    },
    'graphene': <String, String>{
      'de': 'Graphen',
      'fr': 'graphène',
      'es': 'grafeno',
      'zh': '石墨烯',
      'ja': 'グラフェン',
      'ko': '그래핀',
    },
    'sensor': <String, String>{
      'de': 'Sensor',
      'fr': 'capteur',
      'es': 'sensor',
      'zh': '传感器',
      'ja': 'センサ',
      'ko': '센서',
    },
    'pressure': <String, String>{
      'de': 'Druck',
      'fr': 'pression',
      'es': 'presión',
      'zh': '压力',
      'ja': '圧力',
      'ko': '압력',
    },
    'neural': <String, String>{
      'de': 'neuronal',
      'fr': 'neuronal',
      'es': 'neuronal',
      'zh': '神经',
      'ja': 'ニューラル',
      'ko': '신경',
    },
    'network': <String, String>{
      'de': 'Netzwerk',
      'fr': 'réseau',
      'es': 'red',
      'zh': '网络',
      'ja': 'ネットワーク',
      'ko': '네트워크',
    },
    'optical': <String, String>{
      'de': 'optisch',
      'fr': 'optique',
      'es': 'óptico',
      'zh': '光学',
      'ja': '光学',
      'ko': '광학',
    },
    'laser': <String, String>{
      'de': 'Laser',
      'fr': 'laser',
      'es': 'láser',
      'zh': '激光',
      'ja': 'レーザー',
      'ko': '레이저',
    },
    'filtration': <String, String>{
      'de': 'Filtration',
      'fr': 'filtration',
      'es': 'filtración',
      'zh': '过滤',
      'ja': 'ろ過',
      'ko': '여과',
    },
    'filter': <String, String>{
      'de': 'Filter',
      'fr': 'filtre',
      'es': 'filtro',
      'zh': '过滤器',
      'ja': 'フィルタ',
      'ko': '필터',
    },
    'apparatus': <String, String>{
      'de': 'Vorrichtung',
      'fr': 'appareil',
      'es': 'aparato',
      'zh': '装置',
      'ja': '装置',
      'ko': '장치',
    },
    'device': <String, String>{
      'de': 'Vorrichtung',
      'fr': 'dispositif',
      'es': 'dispositivo',
      'zh': '设备',
      'ja': 'デバイス',
      'ko': '장치',
    },
    'method': <String, String>{
      'de': 'Verfahren',
      'fr': 'procédé',
      'es': 'método',
      'zh': '方法',
      'ja': '方法',
      'ko': '방법',
    },
    'system': <String, String>{
      'de': 'System',
      'fr': 'système',
      'es': 'sistema',
      'zh': '系统',
      'ja': 'システム',
      'ko': '시스템',
    },
    'composition': <String, String>{
      'de': 'Zusammensetzung',
      'fr': 'composition',
      'es': 'composición',
      'zh': '组合物',
      'ja': '組成物',
      'ko': '조성물',
    },
    'coating': <String, String>{
      'de': 'Beschichtung',
      'fr': 'revêtement',
      'es': 'recubrimiento',
      'zh': '涂层',
      'ja': 'コーティング',
      'ko': '코팅',
    },
    'layer': <String, String>{
      'de': 'Schicht',
      'fr': 'couche',
      'es': 'capa',
      'zh': '层',
      'ja': '層',
      'ko': '층',
    },
    'semiconductor': <String, String>{
      'de': 'Halbleiter',
      'fr': 'semi-conducteur',
      'es': 'semiconductor',
      'zh': '半导体',
      'ja': '半導体',
      'ko': '반도체',
    },
    'solar': <String, String>{
      'de': 'Solar',
      'fr': 'solaire',
      'es': 'solar',
      'zh': '太阳能',
      'ja': '太陽',
      'ko': '태양광',
    },
    'hydrogen': <String, String>{
      'de': 'Wasserstoff',
      'fr': 'hydrogène',
      'es': 'hidrógeno',
      'zh': '氢',
      'ja': '水素',
      'ko': '수소',
    },
    'valve': <String, String>{
      'de': 'Ventil',
      'fr': 'soupape',
      'es': 'válvula',
      'zh': '阀',
      'ja': '弁',
      'ko': '밸브',
    },
    'pump': <String, String>{
      'de': 'Pumpe',
      'fr': 'pompe',
      'es': 'bomba',
      'zh': '泵',
      'ja': 'ポンプ',
      'ko': '펌프',
    },
    'turbine': <String, String>{
      'de': 'Turbine',
      'fr': 'turbine',
      'es': 'turbina',
      'zh': '涡轮机',
      'ja': 'タービン',
      'ko': '터빈',
    },
    'antenna': <String, String>{
      'de': 'Antenne',
      'fr': 'antenne',
      'es': 'antena',
      'zh': '天线',
      'ja': 'アンテナ',
      'ko': '안테나',
    },
    'antibody': <String, String>{
      'de': 'Antikörper',
      'fr': 'anticorps',
      'es': 'anticuerpo',
      'zh': '抗体',
      'ja': '抗体',
      'ko': '항체',
    },
    'vaccine': <String, String>{
      'de': 'Impfstoff',
      'fr': 'vaccin',
      'es': 'vacuna',
      'zh': '疫苗',
      'ja': 'ワクチン',
      'ko': '백신',
    },
    'alloy': <String, String>{
      'de': 'Legierung',
      'fr': 'alliage',
      'es': 'aleación',
      'zh': '合金',
      'ja': '合金',
      'ko': '합금',
    },
    'ceramic': <String, String>{
      'de': 'Keramik',
      'fr': 'céramique',
      'es': 'cerámica',
      'zh': '陶瓷',
      'ja': 'セラミック',
      'ko': '세라믹',
    },
    'quantum': <String, String>{
      'de': 'Quanten',
      'fr': 'quantique',
      'es': 'cuántico',
      'zh': '量子',
      'ja': '量子',
      'ko': '양자',
    },
    'robot': <String, String>{
      'de': 'Roboter',
      'fr': 'robot',
      'es': 'robot',
      'zh': '机器人',
      'ja': 'ロボット',
      'ko': '로봇',
    },
  };

  /// Translates known technical terms from [englishQuery] into [targetLang].
  /// Returns `null` if no terms in [englishQuery] matched the built-in map.
  String? translateFromEnglish(String englishQuery, String targetLang) {
    final lang = targetLang.trim().toLowerCase();
    if (lang == 'en' || lang == 'ru') return null;

    final tokens = englishQuery
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll(RegExp(r'[^\p{L}\p{N}-]+', unicode: true), ''))
        .where((t) => t.isNotEmpty);

    final translated = <String>[];
    final seen = <String>{};
    var matchedAny = false;

    for (final token in tokens) {
      final entry = _enToLang[token] ?? _enToLang[_singularize(token)];
      final term = entry?[lang];
      if (term != null && term.isNotEmpty) {
        matchedAny = true;
        if (seen.add(term.toLowerCase())) {
          translated.add(term);
        }
      }
    }

    if (!matchedAny || translated.isEmpty) {
      return null;
    }
    return translated.join(' ');
  }

  static String _singularize(String token) {
    if (token.length > 4 && token.endsWith('ies')) {
      return '${token.substring(0, token.length - 3)}y';
    }
    if (token.length > 3 && token.endsWith('s') && !token.endsWith('ss')) {
      return token.substring(0, token.length - 1);
    }
    return token;
  }
}
