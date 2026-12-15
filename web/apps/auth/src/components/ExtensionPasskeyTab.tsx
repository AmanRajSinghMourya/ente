import { VerifyingPasskey } from "ente-accounts/components/LoginComponents";
import { savedPartialLocalUser } from "ente-accounts/services/accounts-db";
import { passkeyVerificationRedirectURL } from "ente-accounts/services/passkey";
import { useBaseContext } from "ente-base/context";
import { useRouter } from "next/router";
import { useEffect, useState, type PropsWithChildren } from "react";

export const ExtensionPasskeyTab = ({ children }: PropsWithChildren) => {
    const { logout, showMiniDialog } = useBaseContext();
    const [user] = useState(savedPartialLocalUser);
    const [accountsURL] = useState(() =>
        localStorage.getItem("passkeyAccountsURL"),
    );
    const passkeySessionID = user?.passkeySessionID;
    const url =
        accountsURL &&
        passkeySessionID &&
        passkeyVerificationRedirectURL(accountsURL, passkeySessionID);
    const { pathname } = useRouter();

    useEffect(() => {
        if (!url || !user.email) {
            window.close();
            return;
        }
        localStorage.removeItem("passkeyAccountsURL");
        window.open(url, "_blank", "noopener");

        const closeIfReplaced = ({ key }: StorageEvent) => {
            if (key == "user" || key == null) window.close();
        };
        window.addEventListener("storage", closeIfReplaced);
        return () => window.removeEventListener("storage", closeIfReplaced);
    }, [user, url]);

    useEffect(() => {
        if (pathname == "/credentials") window.close();
    }, [pathname]);

    if (pathname == "/passkeys/recover") return children;
    if (!user?.email || !passkeySessionID || !url) return null;
    return (
        <VerifyingPasskey
            email={user.email}
            {...{ passkeySessionID, logout, showMiniDialog }}
            onRetry={() => window.open(url, "_blank", "noopener")}
        />
    );
};
