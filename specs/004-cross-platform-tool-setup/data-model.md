# Data Model: Cross-Platform Tool Setup

This feature does not introduce application data or durable structured state. It manages two local configuration artifacts.

## Installer-owned shell block

- **Purpose**: Add Ranger and Clerk's checkout directories to PATH for future shell sessions.
- **Location**: The supported default shell's startup file or files under the current user's home.
- **Content**: A versioned pair of exact start/end markers around the command paths and idempotent PATH logic.
- **Validation**: The markers must be either absent or appear once in the expected order. An incomplete, duplicated or malformed block is refused without rewriting the file.
- **Lifecycle**: Install adds or refreshes one valid block; repeat install does not duplicate it; clear removes only a valid marked block and preserves surrounding content.

## Unix command launchers

- **Purpose**: Expose the command names `ranger` and `clerk` through the source checkout.
- **Location**: One launcher beside each tool's source entry point.
- **Validation**: Launchers must be executable, resolve their target relative to their own location, forward arguments, and propagate the child process exit code.
- **Lifecycle**: They are part of the checkout and remain in place after clear. Ranger's published output is also retained.
