#import <Cocoa/Cocoa.h>
/* On a Mermaid code block's text: the block's number (NSNumber). See diagram.h. */
extern NSAttributedStringKey const MdvDiagramAttribute;
NSAttributedString *mdv_render_data(NSData *data, NSURL *url, CGFloat size, NSError **error);
NSTextView *mdv_text_view(NSRect frame);
void mdv_update_reading_layout(NSTextView *view);
