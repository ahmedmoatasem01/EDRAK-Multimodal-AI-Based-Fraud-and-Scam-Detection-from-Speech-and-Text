/// Letters that people write in two ways count as the same, in English and in Arabic.
String forSearch(String text) => text
    .toLowerCase()
    // The small signs above and below Arabic letters, and the line that makes a word longer.
    .replaceAll(RegExp('[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp('[\u0622\u0623\u0625\u0671]'), '\u0627')
    .replaceAll('\u0649', '\u064A')
    .replaceAll('\u0629', '\u0647')
    .trim();
