#import <Cocoa/Cocoa.h>

/* Ghostty is private to the implementation; the renderer and Quick Look do not link it. */
@interface MdvTerminalController : NSViewController
@property (nonatomic,copy) void (^documentChanged)(void);
@property (nonatomic,copy) void (^sessionChanged)(void);
@property (nonatomic,readonly) BOOL running;
@property (nonatomic,readonly) BOOL hasSession;
@property (nonatomic,readonly) NSString *status;
@property (nonatomic,readonly) BOOL usesDocumentContext;
/* The built-in Pi has no model provider yet: show sign-in choices. `problem` is nil the
   first time, or says why the last sign-in did not work. */
@property (nonatomic,copy) void (^signInNeeded)(NSString *problem);
/* Runs Pi's own sign-in (`pi auth login`) in the terminal, then starts Pi once it worked. */
- (void)signInTo:(NSString *)provider withAPIKey:(BOOL)apiKey;
/* Starts Pi without a provider, for its own /login. */
- (void)startWithoutSignIn;
- (void)startForDocument:(NSURL *)url;
- (void)stop;
- (void)setTerminalVisible:(BOOL)visible;
- (void)focusTerminal;
/* Used by native integration tests; never starts an AI task. */
- (BOOL)startCommand:(NSString *)command directory:(NSURL *)directory environment:(NSDictionary *)environment;
- (NSString *)screenText;
@end

BOOL mdv_terminal_settings(NSWindow *parent);
/* The chosen agent: "pi" (bundled, the default), "claude", or "codex". */
NSString *mdv_selected_agent(void);
NSString *mdv_shell_quote(NSString *value);
/* Whether Pi has a usable model, without starting a session or using the network. */
void mdv_pi_ready(NSString *pi, NSDictionary *environment, void (^completion)(BOOL));
void mdv_resolve_agent(NSString *agent, NSString *override, void (^completion)(NSString *,NSDictionary *,NSString *));

BOOL mdv_document_context_enabled(void);
NSString *mdv_document_instructions(NSURL *url);
void mdv_prepare_agent(NSString *agent, NSString *executablePath, NSURL *url, NSDictionary *environment, BOOL contextEnabled, void (^completion)(NSArray<NSString *> *,NSString *));
