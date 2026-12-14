#import "native.h"
#import "diagram.h"
#import <assert.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>

static BOOL await(BOOL (^condition)(void)) {
    NSDate *limit=[NSDate dateWithTimeIntervalSinceNow:60];
    while(!condition() && limit.timeIntervalSinceNow>0) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    return condition();
}
static NSUInteger attachments(NSAttributedString *document) {
    __block NSUInteger count=0;
    [document enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0,document.length) options:0 usingBlock:^(id value, NSRange range, BOOL *stop) {
        (void)range; (void)stop; if(value) count++;
    }];
    return count;
}
static NSAttributedString *draw(NSAttributedString *document, BOOL dark, CGFloat scale) {
    __block NSAttributedString *drawn=nil;
    NSAttributedString *first=mdv_apply_diagrams(document,dark,scale,^(NSAttributedString *result) { drawn=result; });
    assert(attachments(first)==0);
    assert(await(^BOOL { return drawn!=nil; }));
    return drawn;
}
static NSData *png(NSAttributedString *document, BOOL dark) {
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,900,800)];
    NSTextView *view=mdv_text_view(scroll.bounds); scroll.documentView=view;
    scroll.appearance=view.appearance=[NSAppearance appearanceNamed:dark?NSAppearanceNameDarkAqua:NSAppearanceNameAqua];
    [view.textStorage setAttributedString:document]; mdv_update_reading_layout(view);
    [view.layoutManager ensureLayoutForTextContainer:view.textContainer]; [view sizeToFit];
    NSBitmapImageRep *bitmap=[view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:bitmap];
    return [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        // A local server the diagram's label tries to load from: nothing may connect.
        int server=socket(AF_INET,SOCK_STREAM,0); struct sockaddr_in address={.sin_family=AF_INET,.sin_addr.s_addr=htonl(INADDR_LOOPBACK)};
        socklen_t length=sizeof address;
        assert(server>=0 && !bind(server,(struct sockaddr *)&address,sizeof address) && !listen(server,4) && !getsockname(server,(struct sockaddr *)&address,&length));
        fcntl(server,F_SETFL,O_NONBLOCK);
        NSString *text=[[NSString stringWithContentsOfFile:@"tests/diagrams.md" encoding:NSUTF8StringEncoding error:nil] stringByReplacingOccurrencesOfString:@"MDV_PORT" withString:@(ntohs(address.sin_port)).stringValue];
        NSError *error=nil;
        NSAttributedString *document=mdv_render_data([text dataUsingEncoding:NSUTF8StringEncoding],[NSURL fileURLWithPath:@"tests/diagrams.md"],15,&error);
        assert(document && mdv_has_diagrams(document));
        assert(!mdv_has_diagrams(mdv_render_data([@"```js\nx\n```\n" dataUsingEncoding:NSUTF8StringEncoding],nil,15,&error)));
        // WebKit is loaded only once a document has a diagram.
        assert(!dlopen("/System/Library/Frameworks/WebKit.framework/WebKit",RTLD_NOLOAD));
        NSAttributedString *light=draw(document,NO,1);
        assert(dlopen("/System/Library/Frameworks/WebKit.framework/WebKit",RTLD_NOLOAD));
        // Ten blocks: eight diagram types, one invalid (kept as code), one with HTML in a label.
        assert(attachments(light)==9);
        assert([light.string containsString:@"this is not a diagram"]);
        assert(![light.string containsString:@"sequenceDiagram"] && [light.string hasSuffix:@"The end.\n"] && [light.string containsString:@"A flowchart:"]);
        // Drawn diagrams are reused, so a reload shows them at once.
        __block BOOL updated=NO;
        NSAttributedString *again=mdv_apply_diagrams(document,NO,1,^(NSAttributedString *result) { (void)result; updated=YES; });
        assert(attachments(again)==9 && !updated);
        NSAttributedString *dark=draw(document,YES,1.4);
        assert(attachments(dark)==9);
        __block CGFloat widest=0;
        [dark enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0,dark.length) options:0 usingBlock:^(NSTextAttachment *attachment, NSRange range, BOOL *stop) {
            (void)range; (void)stop; if(!attachment) return;
            assert(attachment.bounds.size.width>40 && attachment.bounds.size.height>20 && attachment.image.size.width>0);
            widest=MAX(widest,attachment.bounds.size.width);
        }];
        assert(widest<=736);
        int client=accept(server,NULL,NULL); assert(client<0); close(server);
        [png(light,NO) writeToFile:@"build/diagrams-light.png" atomically:YES];
        [png(dark,YES) writeToFile:@"build/diagrams-dark.png" atomically:YES];
        puts("Diagram tests passed: lazy WebKit, eight diagram types, lists, invalid source kept, cache, dark mode, zoom, width limit, no network.");
    }
    return 0;
}
