/// Every sound of the app and the switch it obeys. A sound has the name of its file in assets/sounds.
library;

enum SoundGroup {
  menus('soundMenus', 'Menus and messages'),
  matches('soundMatches', 'Matches and auctions'),
  // Not soundVoices: v0.0.6 kept that as off for everyone, chosen or not
  voices('voiceCommentary', 'Voice commentary'),
  waves('soundWaves', 'Waves on Home');

  const SoundGroup(this.setting, this.title);
  final String setting, title;
}

enum Sound {
  open(.menus),
  glory(.menus),
  immortal(.menus),
  friendly(.menus),
  menuOpen(.menus),
  menuClose(.menus),
  pull(.menus),
  caught(.menus),
  message(.menus),
  toss(.matches),
  pitch(.matches),
  bat1(.matches),
  bat2(.matches),
  bat3(.matches),
  gloves(.matches),
  four(.matches),
  six(.matches),
  wicket(.matches),
  wicketAgainst(.matches),
  win(.matches),
  loss(.matches),
  up(.matches),
  crown(.matches),
  lot(.matches),
  bid(.matches),
  own(.matches),
  outbid(.matches),
  tick(.matches),
  sold(.matches),
  unsold(.matches),
  gavel(.matches),
  home(.waves);

  const Sound(this.group);
  final SoundGroup group;
}
