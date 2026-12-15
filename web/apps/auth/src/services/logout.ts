import { accountLogout } from "ente-accounts/services/logout";
import { isExtension } from "ente-base/app";
import { clearAuthenticatedSession } from "./authenticated-session";
import { clearExtensionUnlock } from "./extension";

export const authLogout = async () => {
    clearAuthenticatedSession();
    await accountLogout();
    if (isExtension) {
        await clearExtensionUnlock();
        window.close();
        return;
    }
    window.location.replace("/");
};
