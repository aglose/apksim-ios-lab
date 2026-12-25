#pragma once
#import <Foundation/Foundation.h>

// What a page's HTML says, with whole addresses.
@interface ApxLinkPage : NSObject
@property(nonatomic, copy) NSString *title;
@property(nonatomic, strong) NSURL *image, *icon, *video;
@end
ApxLinkPage *ApxLinkRead(NSString *html, NSURL *base);
NSItemProvider *ApxLinkProvider(NSData *data, NSString *type);
