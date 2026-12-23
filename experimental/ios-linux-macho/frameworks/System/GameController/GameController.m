// Names only: @available says that this system has them, and apps read the elements' names before they look for a
// controller. The classes are missing, so there never is one.
#import <Foundation/Foundation.h>

NSNotificationName const GCControllerDidConnectNotification = @"GCControllerDidConnectNotification",
                         GCControllerDidDisconnectNotification = @"GCControllerDidDisconnectNotification",
                         GCKeyboardDidConnectNotification = @"GCKeyboardDidConnectNotification",
                         GCKeyboardDidDisconnectNotification = @"GCKeyboardDidDisconnectNotification",
                         GCMouseDidConnectNotification = @"GCMouseDidConnectNotification",
                         GCMouseDidDisconnectNotification = @"GCMouseDidDisconnectNotification";
NSString *const GCInputButtonA = @"Button A", *const GCInputButtonB = @"Button B", *const GCInputButtonX = @"Button X",
                *const GCInputButtonY = @"Button Y", *const GCInputDirectionalDpad = @"Direction Pad",
                *const GCInputLeftThumbstick = @"Left Thumbstick", *const GCInputRightThumbstick = @"Right Thumbstick",
                *const GCInputLeftShoulder = @"Left Shoulder", *const GCInputRightShoulder = @"Right Shoulder",
                *const GCInputLeftTrigger = @"Left Trigger", *const GCInputRightTrigger = @"Right Trigger",
                *const GCInputLeftThumbstickButton = @"Left Thumbstick Button",
                *const GCInputRightThumbstickButton = @"Right Thumbstick Button",
                *const GCInputButtonHome = @"Button Home", *const GCInputButtonMenu = @"Button Menu",
                *const GCInputButtonOptions = @"Button Options";
