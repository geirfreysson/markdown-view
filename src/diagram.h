#import <Cocoa/Cocoa.h>

/* Mermaid diagrams for the macOS app (Quick Look keeps showing their source).
   Returns the document with every diagram drawn so far in place of its code block. If
   some still need drawing, they are drawn in the background and `update` later receives
   the document with all of them, on the main thread; it is never called otherwise.
   Blocks Mermaid rejects stay as code. Main thread only. */
NSAttributedString *mdv_apply_diagrams(NSAttributedString *document, BOOL dark, CGFloat scale, void (^update)(NSAttributedString *));
BOOL mdv_has_diagrams(NSAttributedString *document);
