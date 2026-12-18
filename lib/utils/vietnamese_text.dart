/// Chuyển chuỗi tiếng Việt về chữ thường, không dấu, để so khớp từ khóa.
String foldVietnamese(String value) {
  const from =
      'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợ'
      'ùúủũụưừứửữựỳýỷỹỵđ';
  const to =
      'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooo'
      'uuuuuuuuuuuyyyyyd';
  final buffer = StringBuffer();
  for (final char in value.toLowerCase().split('')) {
    final index = from.indexOf(char);
    buffer.write(index == -1 ? char : to[index]);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}
