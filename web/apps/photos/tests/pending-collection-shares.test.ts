import type { LocalUser } from "ente-accounts/services/user";
import { encryptBox, generateKey } from "ente-base/crypto";
import { apiURL } from "ente-base/origins";
import {
    bindCollectionSession,
    pullCollections,
    respondToCollectionShareRequest,
    unbindCollectionSession,
} from "ente-new/photos/services/collection";
import {
    saveCollections,
    saveCollectionsUpdationTime,
} from "ente-new/photos/services/photos-fdb";
import { openCollectionKey, type Session } from "ente-photos-wasm";
import { afterEach, beforeEach, expect, test, vi } from "vitest";
import {
    galleryReducer,
    initialGalleryState,
} from "../src/components/gallery/reducer";

vi.mock("ente-base/crypto", () => import("ente-base/crypto/libsodium"));
vi.mock("ente-base/http", () => ({
    authenticatedRequestHeaders: async () => ({}),
    ensureOk: vi.fn(),
}));
vi.mock("ente-base/origins", () => ({
    apiURL: vi.fn(async (path: string) => path),
}));
vi.mock("ente-photos-wasm", () => ({ openCollectionKey: vi.fn() }));
vi.mock("ente-new/photos/services/photos-fdb", () => ({
    savedCollections: async () => [],
    savedCollectionsUpdationTime: async () => 50,
    removeCollectionIDLastSyncTime: vi.fn(),
    saveCollections: vi.fn(),
    saveCollectionsUpdationTime: vi.fn(),
}));

const invitedBy = { id: 3, email: "admin@example.org" };
const album = {
    id: 10,
    name: "Maple",
    owner: { id: 2, email: "owner@example.org" },
    type: "album",
    encryptedKey: "sealed",
    updationTime: 60,
};
const fetchMock = vi.fn<typeof fetch>();

let key: string;
beforeEach(async () => {
    key = await generateKey();
    vi.mocked(openCollectionKey).mockResolvedValue(key);
    bindCollectionSession({ acceptsPq: true } as Session);
    vi.stubGlobal("fetch", fetchMock);
});

afterEach(() => {
    unbindCollectionSession();
    vi.unstubAllGlobals();
    vi.clearAllMocks();
});

test("an empty collection diff can include separate invitations from one sender", async () => {
    const { encryptedData, nonce } = await encryptBox(
        new TextEncoder().encode("Cedar"),
        key,
    );
    fetchMock.mockResolvedValueOnce(
        Response.json({
            collections: [],
            pendingShares: [
                { ...album, invitedBy },
                {
                    ...album,
                    id: 11,
                    name: "",
                    encryptedName: encryptedData,
                    nameDecryptionNonce: nonce,
                    invitedBy,
                },
            ],
        }),
    );

    expect(await pullCollections(true)).toEqual({
        collections: [],
        pendingShares: [
            { collectionID: 10, albumName: "Maple", invitedBy },
            { collectionID: 11, albumName: "Cedar", invitedBy },
        ],
    });
    expect(apiURL).toHaveBeenCalledExactlyOnceWith("/collections/v2", {
        sinceTime: 50,
        pq: true,
        includePendingShares: true,
    });
    expect(fetchMock).toHaveBeenCalledOnce();
    expect(saveCollections).not.toHaveBeenCalled();
    expect(saveCollectionsUpdationTime).not.toHaveBeenCalled();
});

test("a bad invitation does not block regular album sync", async () => {
    fetchMock.mockResolvedValueOnce(
        Response.json({ collections: [album], pendingShares: [{ id: 11 }] }),
    );
    const { collections, pendingShares } = await pullCollections(true);
    expect(pendingShares).toEqual([]);
    expect(collections.map((c) => c.id)).toEqual([10]);
    expect(saveCollections).toHaveBeenCalledWith(collections);
    expect(saveCollectionsUpdationTime).toHaveBeenCalledWith(60);
});

test("without opt-in no pending shares are requested or opened", async () => {
    fetchMock.mockResolvedValueOnce(
        Response.json({
            collections: [],
            pendingShares: [{ ...album, invitedBy }],
        }),
    );
    expect((await pullCollections(false)).pendingShares).toEqual([]);
    expect(apiURL).toHaveBeenCalledExactlyOnceWith("/collections/v2", {
        sinceTime: 50,
        pq: true,
    });
    expect(openCollectionKey).not.toHaveBeenCalled();
});

test("a removal keeps its invitation while an accepted album drops it", async () => {
    fetchMock.mockResolvedValueOnce(
        Response.json({
            collections: [
                album,
                {
                    id: 11,
                    owner: { id: 2 },
                    type: "album",
                    encryptedKey: "",
                    updationTime: 62,
                    isDeleted: true,
                },
            ],
            pendingShares: [
                { ...album, invitedBy },
                { ...album, id: 11, invitedBy },
            ],
        }),
    );
    const state = galleryReducer(
        { ...initialGalleryState, user: { id: 1 } as LocalUser },
        { type: "setCollections", ...(await pullCollections(true)) },
    );
    expect(state.pendingShares.map((share) => share.collectionID)).toEqual([
        11,
    ]);
    expect([...state.collectionNameByID.keys()]).toEqual([10]);
});

test.each([
    ["accept", false, { autoAcceptFuture: false }],
    ["accept", true, { autoAcceptFuture: true }],
    ["decline", true, {}],
] as const)(
    "responding to one album sends %s with checkbox %s",
    async (decision, checked, preference) => {
        const share = { collectionID: 10, albumName: "Maple", invitedBy };
        fetchMock.mockResolvedValueOnce(new Response());
        await respondToCollectionShareRequest(share, decision, checked);

        expect(fetchMock).toHaveBeenCalledOnce();
        const [url, request] = fetchMock.mock.calls[0]!;
        expect(url).toBe(`/collections/share-requests/${decision}`);
        expect(request?.method).toBe("POST");
        expect(JSON.parse(request?.body as string)).toEqual({
            inviterUserID: invitedBy.id,
            collectionIDs: [10],
            ...preference,
        });
    },
);

test("answering one invitation leaves the other from the same sender", () => {
    const maple = { collectionID: 10, albumName: "Maple", invitedBy };
    const cedar = { collectionID: 11, albumName: "Cedar", invitedBy };
    const state = galleryReducer(
        { ...initialGalleryState, pendingShares: [maple, cedar] },
        { type: "removePendingShare", collectionID: 10 },
    );
    expect(state.pendingShares).toEqual([cedar]);
});
