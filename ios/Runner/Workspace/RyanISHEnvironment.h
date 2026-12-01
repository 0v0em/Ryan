#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// iSH kernel/exec.c limits each argv/envp string block to 32 guest 4 KiB pages.
extern const NSUInteger RyanISHEnvironmentMaxBytes;

typedef NS_ENUM(NSInteger, RyanISHEnvironmentError) {
    RyanISHEnvironmentErrorNone,
    RyanISHEnvironmentErrorInvalidEntry,
    RyanISHEnvironmentErrorTooLarge,
};

/// Encodes all UTF-8 NAME=value entries, including their NUL terminators and
/// the final empty entry required by do_execve. Never returns a partial block.
NSData * _Nullable RyanISHEncodeEnvironment(
    NSDictionary<NSString *, NSString *> *environment,
    RyanISHEnvironmentError *error);

NSString *RyanISHEnvironmentErrorMessage(RyanISHEnvironmentError error);

NS_ASSUME_NONNULL_END
