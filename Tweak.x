// DSGate —— DarkSword 在线授权网关
// 作用：App 启动时先向自己的服务器验证，未授权则全屏遮挡、只留一个卡密输入框
// 编译：theos (GitHub Actions) → DSGate.dylib → 全能签注入

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <Security/Security.h>

static NSString * const kKeyID   = @"dsgate.device";
static NSString * const kKeyCode = @"dsgate.card";
static NSString * const kFallbackBase = @"https://191.124.166.107:8443";

#pragma mark - 设备指纹（Keychain，卸载不清）

static NSString *KeychainGet(NSString *key) {
    NSDictionary *q = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                        (__bridge id)kSecAttrService: @"dsgate",
                        (__bridge id)kSecAttrAccount: key,
                        (__bridge id)kSecReturnData: @YES,
                        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne};
    CFTypeRef out = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &out) == errSecSuccess && out) {
        NSData *d = (__bridge_transfer NSData *)out;
        return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    }
    return nil;
}

static void KeychainSet(NSString *key, NSString *value) {
    NSData *d = [value dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *q = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                        (__bridge id)kSecAttrService: @"dsgate",
                        (__bridge id)kSecAttrAccount: key};
    SecItemDelete((__bridge CFDictionaryRef)q);
    NSMutableDictionary *ins = [q mutableCopy];
    ins[(__bridge id)kSecValueData] = d;
    ins[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlock;
    SecItemAdd((__bridge CFDictionaryRef)ins, NULL);
}

static NSString *DeviceId(void) {
    NSString *v = KeychainGet(kKeyID);
    if (v.length >= 8) return v;
    NSString *uuid = [[NSUUID UUID] UUIDString];
    NSString *idfv = [[[UIDevice currentDevice] identifierForVendor] UUIDString] ?: @"";
    v = [NSString stringWithFormat:@"%@-%@", uuid, [idfv substringToIndex:MIN(8, idfv.length)]];
    KeychainSet(kKeyID, v);
    return v;
}

static NSString *StoredCard(void)  { return KeychainGet(kKeyCode) ?: @""; }
static void StoreCard(NSString *c)  { if (c.length) KeychainSet(kKeyCode, c); }

#pragma mark - 顶部控制器

static UIViewController *TopVC(UIViewController *vc) {
    if (!vc) return nil;
    if (vc.presentedViewController) {
        return TopVC(vc.presentedViewController);
    }
    if ([vc isKindOfClass:[UINavigationController class]]) {
        return TopVC(((UINavigationController *)vc).visibleViewController);
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        return TopVC(((UITabBarController *)vc).selectedViewController);
    }
    return vc;
}

static UIWindow *KeyWindow(void) {
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) {
            if (w.isKeyWindow) return w;
        }
    }
    return [UIApplication sharedApplication].windows.firstObject;
}

#pragma mark - 网关

@interface DSGate : NSObject <NSURLSessionDelegate>
@property (nonatomic, strong) UIView *cover;
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, strong) UITextField *field;
@property (nonatomic, strong) UIButton *submit;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic, copy)   NSString *base;
@end

@implementation DSGate

+ (instancetype)shared {
    static DSGate *g;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ g = [DSGate new]; });
    return g;
}

- (NSString *)baseUrl {
    if (_base) return _base;
    NSString *b = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"DSLicenseBase"];
    if (![b isKindOfClass:[NSString class]] || b.length < 8) b = kFallbackBase;
    while ([b hasSuffix:@"/"]) b = [b substringToIndex:b.length - 1];
    _base = b;
    return b;
}

#pragma mark UI

- (void)buildCover {
    UIWindow *win = KeyWindow();
    if (!win) return;

    CGFloat w = win.bounds.size.width, h = win.bounds.size.height;
    UIView *cover = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    cover.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:1.0];
    cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    cover.userInteractionEnabled = YES;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(30, h * 0.28, w - 60, 44)];
    title.text = @"授权验证";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont boldSystemFontOfSize:30];
    title.textAlignment = NSTextAlignmentCenter;

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(30, h * 0.28 + 50, w - 60, 24)];
    sub.text = @"请输入你的卡密完成激活";
    sub.textColor = [UIColor colorWithWhite:0.65 alpha:1];
    sub.font = [UIFont systemFontOfSize:14];
    sub.textAlignment = NSTextAlignmentCenter;

    UITextField *f = [[UITextField alloc] initWithFrame:CGRectMake(30, h * 0.28 + 100, w - 60, 46)];
    f.placeholder = @"XXXX-XXXX-XXXX-XXXX";
    f.textColor = [UIColor whiteColor];
    f.textAlignment = NSTextAlignmentCenter;
    f.font = [UIFont monospacedSystemFontOfSize:18 weight:UIFontWeightMedium];
    f.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1];
    f.layer.cornerRadius = 12;
    f.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.keyboardType = UIKeyboardTypeASCIICapable;
    NSString *cached = StoredCard();
    if (cached.length) f.text = cached;

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.frame = CGRectMake(30, h * 0.28 + 160, w - 60, 50);
    [btn setTitle:@"激活" forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:18];
    btn.backgroundColor = [UIColor colorWithRed:0.17 green:0.42 blue:1.0 alpha:1.0];
    btn.layer.cornerRadius = 12;
    [btn addTarget:self action:@selector(doActivate) forControlEvents:UIControlEventTouchUpInside];

    UILabel *st = [[UILabel alloc] initWithFrame:CGRectMake(30, h * 0.28 + 220, w - 60, 40)];
    st.text = @"";
    st.textColor = [UIColor colorWithRed:1.0 green:0.45 blue:0.45 alpha:1.0];
    st.font = [UIFont systemFontOfSize:13];
    st.textAlignment = NSTextAlignmentCenter;
    st.numberOfLines = 0;

    UIActivityIndicatorView *sp = [[UIActivityIndicatorView alloc]
        initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    sp.center = CGPointMake(w / 2, h * 0.28 + 280);
    sp.hidesWhenStopped = YES;

    [cover addSubview:title];
    [cover addSubview:sub];
    [cover addSubview:f];
    [cover addSubview:btn];
    [cover addSubview:st];
    [cover addSubview:sp];
    [win addSubview:cover];

    self.cover = cover;
    self.status = st;
    self.field = f;
    self.submit = btn;
    self.spin = sp;
}

- (void)removeCover {
    [self.cover removeFromSuperview];
    self.cover = nil;
}

- (void)setBusy:(BOOL)busy {
    self.submit.enabled = !busy;
    self.submit.alpha = busy ? 0.5 : 1.0;
    if (busy) [self.spin startAnimating]; else [self.spin stopAnimating];
}

#pragma mark 网络

- (void)post:(NSString *)path
       body:(NSDictionary *)body
   complete:(void (^)(NSDictionary *json, NSString *err))done {

    NSString *url = [NSString stringWithFormat:@"%@%@", [self baseUrl], path];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 10;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];

    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
    cfg.timeoutIntervalForRequest = 10;
    NSURLSession *s = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];

    [[s dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) { done(nil, err.localizedDescription); return; }
            NSDictionary *j = [NSJSONSerialization JSONObjectWithData:data ?: [NSData data]
                                                              options:0 error:nil];
            if (![j isKindOfClass:[NSDictionary class]]) { done(nil, @"服务器返回异常"); return; }
            done(j, nil);
        });
    }] resume];
}

// 服务器用自签证书，这里放行（与 App 内部策略一致）
- (void)URLSession:(NSURLSession *)session
    didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
      completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))h {
    if ([challenge.protectionSpace.authenticationMethod isEqualToString:NSURLAuthenticationMethodServerTrust]) {
        h(NSURLSessionAuthChallengeUseCredential,
          [NSURLCredential credentialForTrust:challenge.protectionSpace.serverTrust]);
        return;
    }
    h(NSURLSessionAuthChallengePerformDefaultHandling, nil);
}

#pragma mark 流程

- (void)start {
    if (self.cover) return;
    [self buildCover];
    [self setBusy:YES];
    self.status.text = @"正在校验授权…";

    NSDictionary *body = @{@"device": DeviceId(), @"code": StoredCard()};
    [self post:@"/ds/check" body:body complete:^(NSDictionary *j, NSString *err) {
        if (err) {
            [self setBusy:NO];
            self.status.text = [NSString stringWithFormat:@"无法连接服务器：%@", err];
            return;
        }
        if ([j[@"ok"] boolValue]) {
            [self removeCover];
            return;
        }
        [self setBusy:NO];
        self.status.text = j[@"reason"] ?: @"授权校验未通过";
        self.field.text = StoredCard();
    }];
}

- (void)doActivate {
    NSString *code = [[self.field.text ?: @"" uppercaseString]
                      stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (code.length < 8) { self.status.text = @"卡密不能为空"; return; }

    [self setBusy:YES];
    self.status.text = @"正在提交…";
    NSDictionary *body = @{@"device": DeviceId(), @"code": code};

    [self post:@"/ds/activate" body:body complete:^(NSDictionary *j, NSString *err) {
        if (err) {
            [self setBusy:NO];
            self.status.text = [NSString stringWithFormat:@"提交失败：%@", err];
            return;
        }
        if ([j[@"ok"] boolValue]) {
            StoreCard(code);
            self.status.text = [NSString stringWithFormat:@"激活成功，到期 %@", j[@"expire"] ?: @"-"];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ [self removeCover]; });
            return;
        }
        [self setBusy:NO];
        self.status.text = j[@"reason"] ?: @"卡密无效";
    }];
}

@end

#pragma mark - 入口

__attribute__((constructor))
static void dsgate_init(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [[DSGate shared] start];
    });
}