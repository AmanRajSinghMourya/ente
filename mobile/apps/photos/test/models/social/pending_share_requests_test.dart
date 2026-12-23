import "package:dio/dio.dart";
import "package:flutter_test/flutter_test.dart";
import "package:photos/gateways/collections/collections_gateway.dart";

void main() {
  final calls = <RequestOptions>[];
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          calls.add(options);
          handler.resolve(
            Response(requestOptions: options, data: <String, dynamic>{}),
          );
        },
      ),
    );
  setUp(calls.clear);

  test("collection sync omits pending shares by default", () async {
    final gateway = CollectionsGateway(dio);
    await gateway.getAll(sinceTime: 9, source: "bg", pq: false);
    await gateway.getAll(sinceTime: 9, source: "fg", pq: true);
    expect(calls.map((call) => call.queryParameters), [
      {"sinceTime": 9, "source": "bg"},
      {"sinceTime": 9, "source": "fg", "pq": true},
    ]);
  });

  test("collection sync requests pending shares when opted in", () async {
    final gateway = CollectionsGateway(dio);
    await gateway.getAll(
      sinceTime: 9,
      source: "fg",
      pq: true,
      includePendingShares: true,
    );
    expect(calls.single.method, "GET");
    expect(calls.single.path, "/collections/v2");
    expect(calls.single.queryParameters, {
      "sinceTime": 9,
      "source": "fg",
      "pq": true,
      "includePendingShares": true,
    });
  });
}
