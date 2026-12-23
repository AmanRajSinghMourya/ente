import "package:dio/dio.dart";
import "package:flutter_test/flutter_test.dart";
import "package:photos/gateways/collections/collections_gateway.dart";
import "package:photos/models/api/collection/user.dart";
import "package:photos/services/collections_service.dart";

void main() {
  group("Pending share requests", () {
    final inviter = User(id: 2, email: "ivy@example.com");
    final camping = (inviter: inviter, collectionID: 10, albumName: "Camping");
    final hiking = (inviter: inviter, collectionID: 11, albumName: "Hiking");
    final service = CollectionsService.instance;
    final requests = service.pendingShareRequests;

    tearDown(service.clearPendingShareRequests);

    test("an omitted snapshot keeps requests and an empty one clears them", () {
      service.replacePendingShareRequests([camping]);
      service.replacePendingShareRequests(null);
      expect(requests.value, [camping]);

      service.replacePendingShareRequests([]);
      expect(requests.value, isEmpty);
    });

    test("a refresh replaces the entire invitation list", () {
      service.replacePendingShareRequests([camping]);
      service.replacePendingShareRequests([hiking]);
      expect(requests.value, [hiking]);
    });

    test("answering one album keeps the other from the same inviter", () {
      service.replacePendingShareRequests([camping, hiking]);
      expect(requests.value, [camping, hiking]);

      service.removePendingShareRequest(camping.collectionID);
      expect(requests.value, [hiking]);

      service.replacePendingShareRequests([camping, hiking]);
      expect(requests.value, [camping, hiking]);
    });

    test("logout clears requests", () {
      service.replacePendingShareRequests([camping]);
      service.clearPendingShareRequests();
      expect(requests.value, isEmpty);
    });
  });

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
