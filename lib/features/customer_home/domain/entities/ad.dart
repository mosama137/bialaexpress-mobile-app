class Ad {
  final int id;
  final String imgUrl;
  const Ad({required this.id, required this.imgUrl});

  Map<String, dynamic> toJson() => {'id': id, 'imgUrl': imgUrl};

  factory Ad.fromJson(Map<String, dynamic> json) => Ad(
        id: json['id'] as int,
        imgUrl: json['imgUrl'] as String,
      );
}
