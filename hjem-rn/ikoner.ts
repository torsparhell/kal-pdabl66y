import type { SymbolViewProps } from 'expo-symbols';
import { Platform } from 'react-native';
import fylt from './ikonskrift';

// Koden bruker Apples navn på ikonene. Android har ikke dem, så her står det tilsvarende i Googles Material-symboler, ett sted
// for alle (Tor 28.12.2026). iPhone og iPad får navnet uendret. Et navn som mangler her, vises som en enkel ring, aldri tomt.
// Prøven i android-bygg/prove-ikoner.py stopper bygget når et ikon koden bruker, mangler.

const NAVN: Record<string, string> = {
  airplane: 'flight', airtag: 'location_on', alarm: 'alarm', alt: 'keyboard_option_key', app: 'crop_square', applewatch: 'watch', archivebox: 'archive', backpack: 'backpack', bag: 'shopping_bag', basket: 'shopping_basket',
  ticket: 'confirmation_number', washer: 'local_laundry_service', dryer: 'local_laundry_service', dishwasher: 'local_laundry_service', oven: 'local_laundry_service',
  banknote: 'payments', backward: 'skip_previous', 'battery.75percent': 'battery_5_bar', 'bed.double': 'bed', bell: 'notifications', 'bell.badge': 'notifications_unread', 'bell.slash': 'notifications_off', bicycle: 'directions_bike', bird: 'raven', 'birthday.cake': 'cake',
  bolt: 'bolt', 'bolt.car': 'electric_car', book: 'menu_book', bookmark: 'bookmark', briefcase: 'work', 'building.columns': 'account_balance', bus: 'directions_bus',
  'arrow.clockwise': 'refresh', 'arrow.counterclockwise': 'replay', 'arrow.down': 'arrow_downward', 'arrow.down.circle': 'arrow_circle_down', 'arrow.down.right': 'south_east', 'arrow.down.right.and.arrow.up.left': 'close_fullscreen', 'arrow.left': 'arrow_back',
  'arrow.right': 'arrow_forward', 'arrow.right.circle': 'arrow_circle_right', 'arrow.triangle.2.circlepath': 'sync', 'arrow.turn.up.right': 'turn_right', 'arrow.up': 'arrow_upward', 'arrow.up.forward.app': 'open_in_new', 'arrow.up.left.and.arrow.down.right': 'open_in_full',
  'arrow.up.right': 'north_east', 'arrow.up.to.line': 'vertical_align_top', 'arrow.uturn.backward': 'undo',
  calendar: 'calendar_month', 'calendar.badge.checkmark': 'event_available', 'calendar.badge.clock': 'calendar_clock', 'calendar.day.timeline.left': 'calendar_view_day', camera: 'photo_camera', car: 'directions_car', cart: 'shopping_cart', 'cart.badge.plus': 'add_shopping_cart', cat: 'pets',
  'chart.bar': 'bar_chart', 'chart.line.uptrend.xyaxis': 'trending_up', checklist: 'checklist', checkmark: 'check', 'checkmark.circle': 'check_circle', 'checkmark.seal': 'verified', 'checkmark.shield': 'verified_user',
  'chevron.down': 'keyboard_arrow_down', 'chevron.left': 'chevron_left', 'chevron.right': 'chevron_right', 'chevron.up': 'keyboard_arrow_up', circle: 'circle', 'circle.dotted': 'data_usage', 'circle.grid.cross': 'gamepad',
  clock: 'schedule', 'clock.arrow.circlepath': 'history', 'clock.badge.exclamationmark': 'alarm_on', cloud: 'cloud', 'cloud.bolt.rain': 'thunderstorm', 'cloud.drizzle': 'rainy_light', 'cloud.fog': 'foggy', 'cloud.heavyrain': 'rainy_heavy', 'cloud.moon': 'partly_cloudy_night', 'cloud.moon.rain': 'rainy',
  'cloud.rain': 'rainy', 'cloud.sleet': 'weather_mix', 'cloud.snow': 'weather_snowy', 'cloud.sun': 'partly_cloudy_day', 'cloud.sun.rain': 'rainy', creditcard: 'credit_card', 'cross.case': 'medical_services', cube: 'deployed_code', 'cup.and.saucer': 'coffee',
  desktopcomputer: 'desktop_windows', dice: 'casino', 'doc.text': 'description', dog: 'pets', 'door.left.hand.closed': 'door_front', 'door.left.hand.open': 'door_open', 'dot.radiowaves.left.and.right': 'sensors', drop: 'water_drop', dumbbell: 'fitness_center',
  envelope: 'mail', 'envelope.badge': 'mark_email_unread', 'envelope.open': 'drafts', 'equal.circle': 'equal', eraser: 'ink_eraser', 'exclamationmark.bubble': 'feedback', 'exclamationmark.triangle': 'warning', eye: 'visibility', 'eye.slash': 'visibility_off',
  fan: 'mode_fan', 'figure.2.arms.open': 'family_restroom', 'figure.arms.open': 'accessibility_new', 'figure.bowling': 'sports', 'figure.flexibility': 'self_improvement', 'figure.hiking': 'hiking', 'figure.mixed.cardio': 'exercise', 'figure.run': 'directions_run', 'figure.skiing.crosscountry': 'downhill_skiing', 'figure.stand': 'man', 'figure.walk': 'directions_walk', 'figure.walk.departure': 'directions_walk',
  film: 'movie', fish: 'set_meal', flag: 'flag', 'flag.checkered': 'sports_score', flame: 'local_fire_department', 'flashlight.on': 'flashlight_on', 'fork.knife': 'restaurant', 'forward.end': 'skip_next', forward: 'fast_forward',
  gamecontroller: 'sports_esports', gearshape: 'settings', gift: 'featured_seasonal_and_gifts', 'globe.europe.africa': 'public', 'gobackward.30': 'replay_30', 'goforward.30': 'forward_30', hammer: 'construction', 'hand.draw': 'draw', 'hand.raised': 'front_hand', 'hand.tap': 'touch_app', 'hand.thumbsdown': 'thumb_down', 'hand.wave': 'waving_hand', 'hands.clap': 'celebration',
  headphones: 'headphones', heart: 'favorite', 'heart.text.square': 'health_metrics', hifispeaker: 'speaker', hourglass: 'hourglass_top', house: 'home', humidity: 'humidity_percentage', icloud: 'cloud', info: 'info', 'info.circle': 'info', ipad: 'tablet', 'ipad.landscape': 'tablet', iphone: 'smartphone',
  key: 'key', keyboard: 'keyboard', laptopcomputer: 'laptop_mac', leaf: 'eco', lightbulb: 'lightbulb', 'lightbulb.slash': 'light_off', 'line.3.horizontal': 'menu', link: 'link', 'list.bullet': 'format_list_bulleted', location: 'near_me', 'location.magnifyingglass': 'location_searching', lock: 'lock', 'lock.open': 'lock_open', lungs: 'pulmonology',
  magnifyingglass: 'search', map: 'map', mappin: 'location_on', 'mappin.and.ellipse': 'location_on', 'mappin.circle': 'location_on', 'menubar.rectangle': 'toolbar', message: 'chat_bubble', mic: 'mic', minus: 'remove', 'minus.circle': 'do_not_disturb_on', moon: 'bedtime', 'moon.haze': 'nights_stay', 'moon.stars': 'nights_stay', 'moon.zzz': 'bedtime',
  'mountain.2': 'landscape', mug: 'local_cafe', 'music.mic': 'mic_external_on', 'music.note': 'music_note', 'music.note.list': 'queue_music', network: 'lan', newspaper: 'newspaper', nosign: 'block', 'note.text': 'sticky_note_2', number: 'tag', oval: 'circle', paintpalette: 'palette', paperclip: 'attach_file', paperplane: 'send', 'party.popper': 'celebration',
  pause: 'pause', pawprint: 'pets', pc: 'computer', pencil: 'edit', person: 'person', 'person.2': 'group', 'person.3': 'groups', 'person.crop.circle': 'account_circle', 'person.crop.circle.badge.checkmark': 'how_to_reg', 'person.crop.square': 'account_box', 'person.fill.badge.plus': 'person_add', 'person.text.rectangle': 'badge', phone: 'call',
  photo: 'image', 'photo.artframe': 'wall_art', 'photo.on.rectangle.angled': 'photo_library', pills: 'pill', pin: 'push_pin', 'pin.slash': 'keep_off', play: 'play_arrow', plus: 'add', 'plus.circle': 'add_circle', 'plus.square.on.square': 'library_add', popcorn: 'movie', power: 'power_settings_new', powerplug: 'power', printer: 'print', qrcode: 'qr_code_2',
  radio: 'radio', 'record.circle': 'radio_button_checked', 'rectangle.on.rectangle': 'filter_none', 'rectangle.portrait.and.arrow.right': 'logout', scalemass: 'monitor_weight', 'scribble.variable': 'gesture', sensor: 'sensors', shield: 'shield', shippingbox: 'package_2', 'shoe.2': 'steps', shower: 'shower', 'slider.horizontal.3': 'tune',
  snow: 'ac_unit', snowflake: 'ac_unit', sofa: 'weekend', sparkle: 'auto_awesome', sparkles: 'auto_awesome', 'speaker.wave.2': 'volume_up', square: 'square', 'square.and.arrow.up': 'share', 'square.and.pencil': 'edit_square', 'square.grid.2x2': 'grid_view', 'square.grid.3x3': 'apps', 'square.on.square.dashed': 'select_all', 'square.stack.3d.up': 'layers', 'square.stack.3d.up.slash': 'layers_clear',
  star: 'star', stop: 'stop', suitcase: 'luggage', 'sun.max': 'sunny', 'sun.min': 'clear_day', sunrise: 'wb_twilight', sunset: 'wb_twilight', 'takeoutbag.and.cup.and.straw': 'fastfood', target: 'target', 'text.bubble': 'chat', 'thermometer.medium': 'device_thermostat', 'thermometer.snowflake': 'severe_cold', 'thermometer.sun': 'thermostat', timer: 'timer', tortoise: 'speed', touchid: 'fingerprint',
  'train.side.front.car': 'train', tram: 'tram', trash: 'delete', tray: 'inbox', tree: 'park', trophy: 'trophy', tshirt: 'apparel', tv: 'tv', umbrella: 'umbrella', 'wand.and.stars': 'wand_stars', waterbottle: 'water_bottle', 'wave.3.right': 'contactless', waveform: 'graphic_eq', 'waveform.path.ecg': 'ecg_heart', wifi: 'wifi', 'wifi.exclamationmark': 'wifi_off',
  wind: 'air', 'windshield.front.and.wiper': 'windshield_defrost_front', wineglass: 'wine_bar', 'wrench.and.screwdriver': 'build', xmark: 'close', 'xmark.circle': 'cancel',
};

/** `name` og `weight` til SymbolView */
export function symbol(navn: string): Pick<SymbolViewProps, 'name' | 'weight'> {
  if (Platform.OS === 'ios') return { name: navn as never };
  const m = (NAVN[navn] ?? NAVN[navn.replace(/\.fill$/, '')] ?? 'circle') as never;
  return { name: { android: m, web: m }, ...(navn.includes('.fill') ? { weight: { ios: 'regular' as const, android: fylt } } : {}) };
}

/** Apples værsymboler har flere farger i seg. Googles har én, så her får de fargen til det viktigste i dem. null: ikke et slikt. */
export function vaerfarge(navn: string, lysTekst: boolean): string | null {
  if (Platform.OS === 'ios') return null;
  if (/bolt/.test(navn)) return lysTekst ? '#FFD66B' : '#C77700';
  if (/rain|drizzle|sleet|drop/.test(navn)) return lysTekst ? '#8CC8FF' : '#2F7FD0';
  if (/snow/.test(navn)) return lysTekst ? '#E3F3FF' : '#5B9BC8';
  if (/^sun|cloud\.sun/.test(navn)) return lysTekst ? '#FFCF4D' : '#E08A00';
  if (/moon/.test(navn)) return lysTekst ? '#D5D2FF' : '#6F6BC8';
  if (/^cloud/.test(navn)) return lysTekst ? '#E6ECF2' : '#8494A5';
  return null;
}
