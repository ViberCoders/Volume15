#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>

#define kDomain CFSTR("com.0utlier.volume15")

// Minimum level: a volume-style slider with the same 16 steps as the buttons.
@interface V15SliderCell : PSTableCell
@end

@implementation V15SliderCell {
	UISlider *_slider;
	UILabel *_title;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
	self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier];
	if (!self) return nil;
	self.selectionStyle = UITableViewCellSelectionStyleNone;

	CFPreferencesAppSynchronize(kDomain);
	float level = [CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("minimumLevel"), kDomain)) floatValue];

	_title = [UILabel new];
	_slider = [UISlider new];
	_slider.maximumValue = 16;
	_slider.value = roundf(level * 16);
	_slider.minimumTrackTintColor = [UIColor colorWithRed:0x8c / 255.0 green:0x51 / 255.0 blue:0xde / 255.0 alpha:1];
	_slider.minimumValueImage = [UIImage systemImageNamed:@"speaker.fill"];
	_slider.maximumValueImage = [UIImage systemImageNamed:@"speaker.wave.3.fill"];
	_slider.tintColor = [UIColor secondaryLabelColor];
	[_slider addTarget:self action:@selector(sliderMoved) forControlEvents:UIControlEventValueChanged];
	[self updateTitle];

	UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[ _title, _slider ]];
	stack.axis = UILayoutConstraintAxisVertical;
	stack.spacing = 8;
	stack.translatesAutoresizingMaskIntoConstraints = NO;
	[self.contentView addSubview:stack];
	[NSLayoutConstraint activateConstraints:@[
		[stack.leadingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.leadingAnchor],
		[stack.trailingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor],
		[stack.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
	]];
	return self;
}

- (void)updateTitle {
	int step = (int)lroundf(_slider.value);
	_title.text = step == 0 ? @"Minimum Level: None"
		: [NSString stringWithFormat:@"Minimum Level: %d%%", (int)lroundf(step * 100 / 16.0f)];
}

- (void)sliderMoved {
	float step = roundf(_slider.value);
	_slider.value = step;
	static float saved = -1;
	if (step == saved) return;
	saved = step;
	[self updateTitle];
	CFPreferencesSetAppValue(CFSTR("minimumLevel"), (__bridge CFPropertyListRef)@(step / 16.0f), kDomain);
	CFPreferencesAppSynchronize(kDomain);
	CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
		CFSTR("com.0utlier.volume15/changed"), NULL, NULL, YES);
}

@end

static void V15Save(NSString *key, id value) {
	CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, kDomain);
	CFPreferencesAppSynchronize(kDomain);
	CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
		CFSTR("com.0utlier.volume15/changed"), NULL, NULL, YES);
	[[NSNotificationCenter defaultCenter] postNotificationName:@"V15Saved" object:nil];
}

static id V15Read(NSString *key) {
	CFPreferencesAppSynchronize(kDomain);
	return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, kDomain));
}

static UIColor *V15Color(NSString *key, NSString *fallback) {
	id value = V15Read(key);
	unsigned int rgb = 0;
	[[NSScanner scannerWithString:[value isKindOfClass:[NSString class]] ? value : fallback] scanHexInt:&rgb];
	return [UIColor colorWithRed:(rgb >> 16 & 0xff) / 255.0 green:(rgb >> 8 & 0xff) / 255.0
	                        blue:(rgb & 0xff) / 255.0 alpha:1];
}

// The status bar pop-up in the chosen colours, two clicks below full volume.
// Same sizes as V15HUD.m.
@interface V15PreviewCell : PSTableCell
@end

@implementation V15PreviewCell {
	UIView *_bar;
	UILabel *_icon;
	NSMutableArray<UIView *> *_dots;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
	self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier];
	if (!self) return nil;
	self.selectionStyle = UITableViewCellSelectionStyleNone;

	_bar = [UIView new];
	_bar.layer.cornerRadius = 4;
	_bar.layer.borderWidth = 1;   // so a bar the colour of the page still shows
	_bar.layer.borderColor = [UIColor systemGrayColor].CGColor;
	_bar.translatesAutoresizingMaskIntoConstraints = NO;
	[self.contentView addSubview:_bar];

	_icon = [UILabel new];
	_icon.text = @"\u266B";
	_icon.font = [UIFont systemFontOfSize:14];
	_icon.textAlignment = NSTextAlignmentCenter;
	NSMutableArray *views = [NSMutableArray arrayWithObject:_icon];
	_dots = [NSMutableArray array];
	for (int i = 0; i < 16; i++) {
		UIView *dot = [UIView new];
		dot.layer.cornerRadius = 3.25;
		[dot.widthAnchor constraintEqualToConstant:6.5].active = YES;
		[dot.heightAnchor constraintEqualToConstant:6.5].active = YES;
		[_dots addObject:dot];
		[views addObject:dot];
	}
	[_icon.widthAnchor constraintEqualToConstant:16].active = YES;

	UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:views];
	row.alignment = UIStackViewAlignmentCenter;
	row.spacing = 2;
	[row setCustomSpacing:4 afterView:_icon];
	row.translatesAutoresizingMaskIntoConstraints = NO;
	[_bar addSubview:row];

	[NSLayoutConstraint activateConstraints:@[
		[_bar.leadingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.leadingAnchor],
		[_bar.trailingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor],
		[_bar.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
		[_bar.heightAnchor constraintEqualToConstant:20],
		[row.centerXAnchor constraintEqualToAnchor:_bar.centerXAnchor],
		[row.centerYAnchor constraintEqualToAnchor:_bar.centerYAnchor],
	]];
	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(showColors) name:@"V15Saved" object:nil];
	[self showColors];
	return self;
}

- (void)showColors {
	UIColor *color = V15Color(@"dotColor", @"FFFFFF");
	_bar.backgroundColor = V15Color(@"backgroundColor", @"000000");
	_icon.textColor = color;
	for (int i = 0; i < 16; i++) {
		_dots[i].backgroundColor = i < 14 ? color : [UIColor clearColor];
		_dots[i].layer.borderColor = color.CGColor;
		_dots[i].layer.borderWidth = i < 14 ? 0 : 1;
	}
}

@end

// Seconds the status bar pop-up stays up: 1 to 5 in half seconds.
@interface V15TimeCell : PSTableCell
@end

@implementation V15TimeCell {
	UISlider *_slider;
	UILabel *_title;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
	self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier];
	if (!self) return nil;
	self.selectionStyle = UITableViewCellSelectionStyleNone;
	id saved = V15Read(@"duration");

	_title = [UILabel new];
	_slider = [UISlider new];
	_slider.minimumValue = 2;   // counted in half seconds
	_slider.maximumValue = 10;
	_slider.value = saved ? roundf([saved floatValue] * 2) : 4;
	_slider.minimumTrackTintColor = [UIColor colorWithRed:0x8c / 255.0 green:0x51 / 255.0 blue:0xde / 255.0 alpha:1];
	[_slider addTarget:self action:@selector(sliderMoved) forControlEvents:UIControlEventValueChanged];
	[self updateTitle];

	UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[ _title, _slider ]];
	stack.axis = UILayoutConstraintAxisVertical;
	stack.spacing = 8;
	stack.translatesAutoresizingMaskIntoConstraints = NO;
	[self.contentView addSubview:stack];
	[NSLayoutConstraint activateConstraints:@[
		[stack.leadingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.leadingAnchor],
		[stack.trailingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor],
		[stack.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
	]];
	return self;
}

- (void)updateTitle {
	_title.text = [NSString stringWithFormat:@"Time On Screen: %g s", roundf(_slider.value) / 2];
}

- (void)sliderMoved {
	float step = roundf(_slider.value);
	_slider.value = step;
	[self updateTitle];
	V15Save(@"duration", @(step / 2));
}

@end

@interface V15RootListController : PSListController <UIColorPickerViewControllerDelegate>
@end

@implementation V15RootListController {
	NSString *_colorKey;
}

- (void)pickColor:(NSString *)key fallback:(NSString *)fallback title:(NSString *)title {
	_colorKey = key;
	UIColorPickerViewController *picker = [UIColorPickerViewController new];
	picker.title = title;
	picker.supportsAlpha = NO;
	picker.selectedColor = V15Color(key, fallback);
	picker.delegate = self;
	[self presentViewController:picker animated:YES completion:nil];
}

- (void)pickBackgroundColor { [self pickColor:@"backgroundColor" fallback:@"000000" title:@"Background"]; }
- (void)pickDotColor { [self pickColor:@"dotColor" fallback:@"FFFFFF" title:@"Dots and Icon"]; }

- (void)resetColors {
	V15Save(@"backgroundColor", nil);
	V15Save(@"dotColor", nil);
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)picker {
	CGFloat r = 0, g = 0, b = 0, a = 0;
	if (![picker.selectedColor getRed:&r green:&g blue:&b alpha:&a]) return;
	V15Save(_colorKey, [NSString stringWithFormat:@"%02X%02X%02X",
		(int)lround(MIN(MAX(r, 0), 1) * 255), (int)lround(MIN(MAX(g, 0), 1) * 255), (int)lround(MIN(MAX(b, 0), 1) * 255)]);
}

- (NSArray *)specifiers {
	if (!_specifiers) {
		_specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
		for (PSSpecifier *specifier in _specifiers) {
			if ([[specifier propertyForKey:@"id"] isEqual:@"credits"]) {
				[specifier setProperty:@"Version " V15_VERSION "\nInspired by PoomSmart" forKey:@"footerText"];
			}
		}
	}
	return _specifiers;
}

// Icon next to the name in the navigation bar.
- (void)viewDidLoad {
	[super viewDidLoad];

	NSBundle *bundle = [NSBundle bundleForClass:[self class]];
	UIImageView *icon = [[UIImageView alloc] initWithImage:
		[UIImage imageWithContentsOfFile:[bundle pathForResource:@"icon-large" ofType:@"png"]]];

	UILabel *name = [UILabel new];
	name.text = @"Volume15";
	name.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];

	UIStackView *title = [[UIStackView alloc] initWithArrangedSubviews:@[ icon, name ]];
	title.spacing = 8;
	title.alignment = UIStackViewAlignmentCenter;
	[NSLayoutConstraint activateConstraints:@[
		[icon.widthAnchor constraintEqualToConstant:29],
		[icon.heightAnchor constraintEqualToConstant:29],
	]];
	self.navigationItem.titleView = title;
}

@end
