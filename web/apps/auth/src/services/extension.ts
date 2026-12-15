import { savedLocalUser } from "ente-accounts/services/accounts-db";
import { masterKeyFromSession } from "./account-keys";

interface Unlock {
    userID: number;
    encryptionKey: string;
}

declare const chrome: {
    storage: {
        session: {
            get: (key: "unlock") => Promise<{ unlock?: Unlock }>;
            set: (items: { unlock: Unlock }) => Promise<void>;
            remove: (key: "unlock") => Promise<void>;
        };
    };
};

export const extensionMasterKey = async () => {
    const user = savedLocalUser();
    if (!user) return;

    const encryptionKey = sessionStorage.getItem("encryptionKey");
    if (encryptionKey) {
        await chrome.storage.session.set({
            unlock: { userID: user.id, encryptionKey },
        });
    } else {
        const { unlock } = await chrome.storage.session.get("unlock");
        if (unlock?.userID !== user.id) return;
        sessionStorage.setItem("encryptionKey", unlock.encryptionKey);
    }
    return masterKeyFromSession();
};

export const clearExtensionUnlock = () =>
    chrome.storage.session.remove("unlock");
