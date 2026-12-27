import { getModules } from "@revenge-mod/modules/finders";
import { withName } from "@revenge-mod/modules/finders/filters";
import { after } from "@revenge-mod/patcher";
import { Clipboard } from "@revenge-mod/externals/react-native-clipboard";
import { ToastActionCreators } from "@revenge-mod/discord/actions";
import { getAssetIdByName } from "@revenge-mod/assets";

function findInTree(root, predicate, seen = new Set()) {
    if (!root || typeof root !== "object" || seen.has(root)) return undefined;
    seen.add(root);

    if (predicate(root)) return root;

    if (Array.isArray(root)) {
        for (const item of root) {
            const found = findInTree(item, predicate, seen);
            if (found) return found;
        }
        return undefined;
    }

    for (const key of Object.keys(root)) {
        // Avoid traversing React internals and cyclic references.
        if (key === "_owner" || key === "_store" || key === "ref") continue;
        const found = findInTree(root[key], predicate, seen);
        if (found) return found;
    }
    return undefined;
}

function getRoleColor(result) {
    const verifiedIcon = findInTree(
        result,
        node => typeof node?.props?.roleColor === "string"
    );
    const roleIcon = findInTree(
        result,
        node => {
            const style = node?.props?.style;
            return Array.isArray(style)
                && style.some(item => item?.borderRadius != null)
                && style.some(item =>
                    typeof item?.backgroundColor === "string"
                    && item.backgroundColor.startsWith("#")
                );
        }
    );

    const style = roleIcon?.props?.style;
    const backgroundColor = Array.isArray(style)
        ? style.find(item =>
            typeof item?.backgroundColor === "string"
            && item.backgroundColor.startsWith("#")
          )?.backgroundColor
        : undefined;

    return backgroundColor ?? verifiedIcon?.props?.roleColor;
}

export default {
    start({ cleanup, logger }) {
        const stopFinding = getModules(withName("ThemedRolePill"), moduleExports => {
            const component =
                typeof moduleExports === "function"
                    ? moduleExports
                    : moduleExports?.default;

            if (typeof component !== "function") {
                logger?.warn?.("ThemedRolePill was found, but no component function was exported.");
                return;
            }

            // The component may be exported directly or as the module default.
            const parent = typeof moduleExports === "function"
                ? { component: moduleExports }
                : moduleExports;
            const key = typeof moduleExports === "function" ? "component" : "default";

            const unpatch = after(parent, key, (_args, result) => {
                if (!result?.props || typeof result.props !== "object") return result;
                if (typeof result.props.onPress !== "function") return result;

                const color = getRoleColor(result);
                if (typeof color !== "string" || !color.startsWith("#")) return result;

                result.props.onLongPress = async () => {
                    try {
                        await Clipboard.setString(color);
                        ToastActionCreators.open("copy-role-color", {
                            text: `Copied role color ${color}`,
                            icon: getAssetIdByName("ic_message_copy"),
                            variant: "success"
                        });
                    } catch (error) {
                        logger?.error?.("Failed to copy role color:", error);
                    }
                };

                return result;
            });

            cleanup(unpatch);
        });

        cleanup(stopFinding);
    }
};
