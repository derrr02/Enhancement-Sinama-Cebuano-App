class SinamaSeedEntry {
  final int falsiID;
  final String word;
  final String vLocation;
  final List<int> translation;

  const SinamaSeedEntry({
    required this.falsiID,
    required this.word,
    required this.vLocation,
    required this.translation,
  });
}

typedef Sinama = SinamaSeedEntry;

const List<Sinama> sinamaSeedEntries = [
  Sinama(
    falsiID: 1,
    word: "aã",
    vLocation: "lib/assets/samaRecords/aã.wav",
    translation: <int>[830],
  ),
  Sinama(
    falsiID: 2,
    word: "abbuhan",
    vLocation: "lib/assets/samaRecords/abbuhan.wav",
    translation: <int>[462],
  ),
  Sinama(
    falsiID: 3,
    word: "abolengok",
    vLocation: "lib/assets/samaRecords/abolengok.wav",
    translation: <int>[413],
  ),
  Sinama(
    falsiID: 4,
    word: "abu",
    vLocation: "lib/assets/samaRecords/abu.wav",
    translation: <int>[3],
  ),
  Sinama(
    falsiID: 5,
    word: "abuhat",
    vLocation: "lib/assets/samaRecords/abuhat.wav",
    translation: <int>[112],
  ),
  Sinama(
    falsiID: 6,
    word: "abuhuk",
    vLocation: "lib/assets/samaRecords/abuhuk.wav",
    translation: <int>[680],
  ),
  Sinama(
    falsiID: 7,
    word: "abuntol",
    vLocation: "lib/assets/samaRecords/abuntol.wav",
    translation: <int>[865],
  ),
  Sinama(
    falsiID: 8,
    word: "addat",
    vLocation: "lib/assets/samaRecords/addat.wav",
    translation: <int>[275],
  ),
  Sinama(
    falsiID: 9,
    word: "agal-agal",
    vLocation: "lib/assets/samaRecords/agal-agal.wav",
    translation: <int>[215],
  ),
  Sinama(
    falsiID: 10,
    word: "agap",
    vLocation: "lib/assets/samaRecords/agap.wav",
    translation: <int>[703],
  ),
];

const Map<int, String> cebuanoSeedMap = {
  3: "Abril",
  112: "bukog",
  215: "langgam",
  275: "dali",
  413: "angimbaw",
  462: "abante",
  680: "pigon",
  703: "pulgada",
  830: "tuko",
  865: "wala",
};
