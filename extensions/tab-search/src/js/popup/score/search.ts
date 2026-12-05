const SyntaxPattern = /[\^$\\.*+?()[\]{}|]/g;
const LowercaseString =
  "abcdefghijklmnopqrstuvwxyzàáâãäåæçèéêëìíîïðñòóôõöøùúûüýþÿāăąćĉċčďđēĕėęěĝğġģĥħĩīĭįıĳĵķĺļľŀłńņňŋōŏőœŕŗřśŝşšţťŧũūŭůűųŵŷźżžƃƅƈƌƒƙơƣƥƨƭưƴƶƹƽǆǉǌǎǐǒǔǖǘǚǜǟǡǣǥǧǩǫǭǯǳǵǻǽǿȁȃȅȇȉȋȍȏȑȓȕȗɓɔɗɘəɛɠɣɨɩɯɲɵʃʈʊʋʒḁḃḅḇḉḋḍḏḑḓḕḗḙḛḝḟḡḣḥḧḩḫḭḯḱḳḵḷḹḻḽḿṁṃṅṇṉṋṍṏṑṓṕṗṙṛṝṟṡṣṥṧṩṫṭṯṱṳṵṷṹṻṽṿẁẃẅẇẉẋẍẏẑẓẕạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ";
const AlphaRegexes = [
  ...LowercaseString,
  ...LowercaseString.toLocaleUpperCase(),
].map((char) => [char, createRegexCI(char)] as const);

// precache the alphabet and other common single chars
const singleAlphaCache = new Map(AlphaRegexes);
const multiCharCache = new Map<string, RegExp>();

function createRegexCI(searchString: string) {
  return new RegExp(searchString.replace(SyntaxPattern, "\\$&"), "i");
}

export function search(string: string, searchString: string) {
  if (searchString.length === 1) {
    const regex = singleAlphaCache.get(searchString);
    if (regex) return string.search(regex);
    return string.indexOf(searchString);
  }

  const regex = multiCharCache.get(searchString) ?? createRegexCI(searchString);
  multiCharCache.delete(searchString);
  multiCharCache.set(searchString, regex);
  if (multiCharCache.size > 1000) {
    const oldest = multiCharCache.keys().next();
    if (!oldest.done) multiCharCache.delete(oldest.value);
  }
  return string.search(regex);
}
