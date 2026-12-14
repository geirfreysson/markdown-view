#import "diagram.h"
#import "native.h"
#import <WebKit/WebKit.h>
#import <dlfcn.h>

/* Diagrams are drawn by Mermaid in an off-screen WKWebView and kept as vector PDF.
   WebKit is loaded on first use, so documents without diagrams never start a browser
   engine. The page cannot reach the network or other files: a content security policy
   blocks every load, the only navigation allowed is the initial blank page, and Mermaid
   runs with securityLevel "strict" (labels are text, no click handlers or links). */

static const NSTimeInterval MdvDiagramTimeout=15;
static const CGFloat MdvDiagramMaxWidth=736; /* The reading column, less its padding. */

@interface MdvDiagram : NSObject
@property NSData *pdf; /* nil when Mermaid rejected the source. */
@property NSSize size;
@end
@implementation MdvDiagram
@end

@interface MdvDiagramJob : NSObject
@property NSString *source;
@property BOOL dark;
@property NSMutableArray<dispatch_block_t> *waiting;
@end
@implementation MdvDiagramJob
@end

@interface MdvDiagramRenderer : NSObject <WKNavigationDelegate>
@property WKWebView *web;
@property BOOL ready;
@property NSMutableArray<MdvDiagramJob *> *queue;
@property MdvDiagramJob *current;
@property NSUInteger attempt;
@property NSMutableDictionary<NSString *,MdvDiagram *> *done;
@end

static NSString *cacheKey(NSString *source, BOOL dark) { return [(dark?@"d":@"l") stringByAppendingString:source]; }

@implementation MdvDiagramRenderer
+ (instancetype)shared {
    static MdvDiagramRenderer *renderer;
    if(!renderer) { renderer=[self new]; renderer.queue=[NSMutableArray new]; renderer.done=[NSMutableDictionary new]; }
    return renderer;
}
- (void)request:(NSString *)source dark:(BOOL)dark then:(dispatch_block_t)then {
    for(MdvDiagramJob *job in [self.queue arrayByAddingObjectsFromArray:self.current?@[self.current]:@[]])
        if(job.dark==dark && [job.source isEqualToString:source]) { [job.waiting addObject:then]; return; }
    MdvDiagramJob *job=[MdvDiagramJob new]; job.source=source; job.dark=dark; job.waiting=[NSMutableArray arrayWithObject:then];
    [self.queue addObject:job]; [self next];
}
- (void)finish:(MdvDiagram *)diagram {
    MdvDiagramJob *job=self.current; self.current=nil;
    self.done[cacheKey(job.source,job.dark)]=diagram;
    for(dispatch_block_t then in job.waiting) then();
    [self next];
}
- (void)fail { [self finish:[MdvDiagram new]]; }
- (void)reset { self.web.navigationDelegate=nil; self.web=nil; self.ready=NO; }
- (void)start {
    static BOOL loaded;
    if(!loaded) loaded=dlopen("/System/Library/Frameworks/WebKit.framework/WebKit",RTLD_LAZY)!=NULL;
    NSString *path=[NSString pathWithComponents:@[NSBundle.mainBundle.resourcePath,@"mermaid",@"mermaid.min.js"]];
    NSString *script=[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    WKWebViewConfiguration *configuration=[NSClassFromString(@"WKWebViewConfiguration") new];
    if(!loaded || !script || !configuration) return;
    configuration.websiteDataStore=[NSClassFromString(@"WKWebsiteDataStore") nonPersistentDataStore];
    [configuration.userContentController addUserScript:[[NSClassFromString(@"WKUserScript") alloc] initWithSource:script injectionTime:WKUserScriptInjectionTimeAtDocumentEnd forMainFrameOnly:YES]];
    self.web=[[NSClassFromString(@"WKWebView") alloc] initWithFrame:NSMakeRect(0,0,1024,768) configuration:configuration];
    [self.web setValue:@NO forKey:@"drawsBackground"];
    self.web.navigationDelegate=self;
    [self.web loadHTMLString:@"<!DOCTYPE html><meta charset=utf-8><meta http-equiv=Content-Security-Policy content=\"default-src 'none'; style-src 'unsafe-inline'; img-src data:; font-src data:\"><style>html,body{margin:0;background:transparent}</style><body>" baseURL:nil];
}
- (void)webView:(WKWebView *)web decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decision {
    (void)web; BOOL initial=!self.ready && [action.request.URL.absoluteString isEqualToString:@"about:blank"];
    decision(initial?WKNavigationActionPolicyAllow:WKNavigationActionPolicyCancel);
}
- (void)webView:(WKWebView *)web didFinishNavigation:(WKNavigation *)navigation {
    (void)navigation; if(web!=self.web) return;
    [web evaluateJavaScript:@"typeof mermaid" completionHandler:^(id type,NSError *error) {
        if(web!=self.web) return;
        if(error || ![type isEqual:@"object"]) { [self reset]; return; }
        self.ready=YES; [self next];
    }];
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)web {
    if(web!=self.web) return;
    [self reset]; if(self.current) [self fail];
}
- (void)next {
    if(self.current || !self.queue.count) return;
    if(!self.web) {
        [self start];
        if(!self.web) { while(self.queue.count) { self.current=self.queue.firstObject; [self.queue removeObjectAtIndex:0]; [self fail]; } return; }
        NSUInteger attempt=++self.attempt;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(MdvDiagramTimeout*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            if(attempt==self.attempt && !self.ready && !self.current) { [self reset]; while(self.queue.count) { self.current=self.queue.firstObject; [self.queue removeObjectAtIndex:0]; [self fail]; } }
        });
    }
    if(!self.ready) return;
    MdvDiagramJob *job=self.current=self.queue.firstObject; [self.queue removeObjectAtIndex:0];
    NSUInteger attempt=++self.attempt; WKWebView *web=self.web;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(MdvDiagramTimeout*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        if(attempt==self.attempt && self.current==job) { [self reset]; [self fail]; }
    });
    NSString *body=@"document.body.replaceChildren();"
        "mermaid.initialize({startOnLoad:false,securityLevel:'strict',theme:dark?'dark':'default',darkMode:dark,"
        "fontFamily:'-apple-system,BlinkMacSystemFont,\"Helvetica Neue\",sans-serif',themeVariables:{background:'transparent'}});"
        "let svg;try{svg=(await mermaid.render('mdv-diagram',source)).svg}catch(e){document.body.replaceChildren();return null}"
        "const host=document.createElement('div');host.innerHTML=svg;document.body.replaceChildren(host);"
        "const el=host.querySelector('svg');if(!el)return null;const box=el.viewBox&&el.viewBox.baseVal;"
        "const w=Math.ceil(box&&box.width?box.width:el.getBoundingClientRect().width),h=Math.ceil(box&&box.height?box.height:el.getBoundingClientRect().height);"
        "el.setAttribute('width',w);el.setAttribute('height',h);el.style.maxWidth='none';el.style.display='block';return [w,h]";
    [web callAsyncJavaScript:body arguments:@{@"source":job.source,@"dark":@(job.dark)} inFrame:nil inContentWorld:[NSClassFromString(@"WKContentWorld") pageWorld] completionHandler:^(id size,NSError *error) {
        if(attempt!=self.attempt) return;
        if(error || ![size isKindOfClass:NSArray.class] || [size count]!=2) { [self fail]; return; }
        CGFloat width=[size[0] doubleValue], height=[size[1] doubleValue];
        if(!(width>0 && height>0 && width<20000 && height<20000)) { [self fail]; return; }
        web.frame=NSMakeRect(0,0,MAX(1024,width),MAX(768,height));
        WKPDFConfiguration *pdf=[NSClassFromString(@"WKPDFConfiguration") new]; pdf.rect=NSMakeRect(0,0,width,height);
        [web createPDFWithConfiguration:pdf completionHandler:^(NSData *data,NSError *pdfError) {
            if(attempt!=self.attempt) return;
            if(pdfError || !data.length) { [self fail]; return; }
            MdvDiagram *diagram=[MdvDiagram new]; diagram.pdf=data; diagram.size=NSMakeSize(width,height);
            [self finish:diagram];
        }];
    }];
}
@end

static NSArray<NSArray *> *diagramBlocks(NSAttributedString *document) {
    NSMutableArray *blocks=[NSMutableArray new];
    [document enumerateAttribute:MdvDiagramAttribute inRange:NSMakeRange(0,document.length) options:0 usingBlock:^(id value, NSRange range, BOOL *stop) {
        (void)stop; if(!value) return;
        NSArray *last=blocks.lastObject;
        /* Runs of one block can be split by other attributes: join them. */
        if(last && [last[0] isEqual:value] && NSMaxRange([last[1] rangeValue])==range.location)
            blocks[blocks.count-1]=@[value,[NSValue valueWithRange:NSUnionRange([last[1] rangeValue],range)]];
        else [blocks addObject:@[value,[NSValue valueWithRange:range]]];
    }];
    return blocks;
}
BOOL mdv_has_diagrams(NSAttributedString *document) { return diagramBlocks(document).count>0; }

NSAttributedString *mdv_apply_diagrams(NSAttributedString *document, BOOL dark, CGFloat scale, void (^update)(NSAttributedString *)) {
    NSArray *blocks=diagramBlocks(document);
    if(!blocks.count) return document;
    MdvDiagramRenderer *renderer=[MdvDiagramRenderer shared];
    NSMutableAttributedString *result=[document mutableCopy];
    NSMutableSet<NSString *> *missing=[NSMutableSet new];
    for(NSArray *block in blocks.reverseObjectEnumerator) {
        NSRange range=[block[1] rangeValue];
        NSString *source=[document.string substringWithRange:range];
        MdvDiagram *diagram=renderer.done[cacheKey(source,dark)];
        if(!diagram) { [missing addObject:source]; continue; }
        if(!diagram.pdf) continue;
        NSImage *image=[[NSImage alloc] initWithData:diagram.pdf]; if(!image) continue;
        CGFloat ratio=MIN(scale,MdvDiagramMaxWidth/diagram.size.width);
        NSTextAttachment *attachment=[NSTextAttachment new]; attachment.image=image;
        attachment.bounds=NSMakeRect(0,0,floor(diagram.size.width*ratio),floor(diagram.size.height*ratio));
        NSMutableParagraphStyle *paragraph=[[document attribute:NSParagraphStyleAttributeName atIndex:range.location effectiveRange:NULL] mutableCopy]?:[NSMutableParagraphStyle new];
        paragraph.headIndent-=12; paragraph.firstLineHeadIndent-=12; /* Code blocks' own padding. */
        paragraph.paragraphSpacingBefore=6; paragraph.paragraphSpacing=12; paragraph.lineSpacing=0;
        NSMutableAttributedString *replacement=[[NSAttributedString attributedStringWithAttachment:attachment] mutableCopy];
        [replacement appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"]];
        [replacement addAttribute:NSParagraphStyleAttributeName value:paragraph range:NSMakeRange(0,replacement.length)];
        [replacement addAttribute:NSToolTipAttributeName value:@"Mermaid diagram. Show Markdown for its source." range:NSMakeRange(0,1)];
        [result replaceCharactersInRange:range withAttributedString:replacement];
    }
    if(missing.count && update) {
        __block NSUInteger remaining=missing.count;
        for(NSString *source in missing) [renderer request:source dark:dark then:^{
            if(--remaining==0) update(mdv_apply_diagrams(document,dark,scale,nil));
        }];
    }
    return result;
}
