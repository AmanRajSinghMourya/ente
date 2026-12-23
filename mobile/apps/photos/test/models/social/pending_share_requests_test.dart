import "package:dio/dio.dart";
import "package:flutter_test/flutter_test.dart";
import "package:photos/gateways/collections/collections_gateway.dart";
import "package:photos/models/api/collection/user.dart";
import "package:photos/service_locator.dart";
import "package:photos/services/collections_service.dart";

void main() {
  final calls = <RequestOptions>[];
  var failRequest = false;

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

    for (final autoAcceptFuture in [false, true]) {
      test(
        "approve one album with autoAcceptFuture=$autoAcceptFuture",
        () async {
          service.replacePendingShareRequests([camping, hiking]);
          await service.respondToCollectionShareRequest(
            camping,
            accept: true,
            autoAcceptFuture: autoAcceptFuture,
          );

          expect(calls.single.method, "POST");
          expect(calls.single.path, "/collections/share-requests/accept");
          expect(calls.single.data, {
            "inviterUserID": 2,
            "collectionIDs": [10],
            "autoAcceptFuture": autoAcceptFuture,
          });
          expect(requests.value, [hiking]);
        },
      );
    }

    test("reject only the selected album and omit the preference", () async {
      service.replacePendingShareRequests([camping, hiking]);
      await service.respondToCollectionShareRequest(
        hiking,
        accept: false,
        autoAcceptFuture: true,
      );

      expect(calls.single.method, "POST");
      expect(calls.single.path, "/collections/share-requests/decline");
      expect(calls.single.data, {
        "inviterUserID": 2,
        "collectionIDs": [11],
      });
      expect(requests.value, [camping]);
    });

    test("a failed decision keeps both invitations", () async {
      service.replacePendingShareRequests([camping, hiking]);
      failRequest = true;
      await expectLater(
        service.respondToCollectionShareRequest(
          camping,
          accept: true,
          autoAcceptFuture: false,
        ),
        throwsA(isA<DioException>()),
      );
      expect(requests.value, [camping, hiking]);
    });

    test("logout clears requests", () {
      service.replacePendingShareRequests([camping]);
      service.clearPendingShareRequests();
      expect(requests.value, isEmpty);
    });
  });

  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          calls.add(options);
          if (failRequest) {
            handler.reject(DioException(requestOptions: options));
            return;
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: options.method == "GET" ? <String, dynamic>{} : null,
            ),
          );
        },
      ),
    );
  setUpAll(() {
    ServiceLocator.instance.enteDio = dio;
  });
  setUp(() {
    calls.clear();
    failRequest = false;
  });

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
