import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import St from 'gi://St';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Calendar from 'resource:///org/gnome/shell/ui/calendar.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

const ZONES = [
    {short: 'US', city: 'Los Angeles', timeZone: 'America/Los_Angeles', hour12: true},
    {short: 'DE', city: 'Berlin', timeZone: 'Europe/Berlin', hour12: false},
    {short: 'JP', city: 'Tokyo', timeZone: 'Asia/Tokyo', hour12: false},
];

function dateParts(date, timeZone) {
    const parts = new Intl.DateTimeFormat('en-US', {
        timeZone,
        year: 'numeric', month: 'numeric', day: 'numeric',
    }).formatToParts(date);
    const values = Object.fromEntries(parts.map(part => [part.type, Number(part.value)]));
    return {year: values.year, month: values.month, day: values.day};
}

function localDateInZone(date, timeZone) {
    const {year, month, day} = dateParts(date, timeZone);
    return new Date(year, month - 1, day);
}

function zoneText(date, zone) {
    const parts = new Intl.DateTimeFormat('en-US', {
        timeZone: zone.timeZone,
        weekday: 'short', month: 'short', day: 'numeric',
        hour: 'numeric', minute: '2-digit',
        hourCycle: zone.hour12 ? 'h12' : 'h23',
    }).formatToParts(date);
    const values = Object.fromEntries(parts.map(part => [part.type, part.value]));
    const time = `${values.hour}:${values.minute}${zone.hour12 ? ` ${values.dayPeriod}` : ''}`;
    return `${zone.short} ${values.weekday} ${values.month} ${values.day} ${time}`;
}

const ZonedCalendar = GObject.registerClass(
class ZonedCalendar extends Calendar.Calendar {
    _init(timeZone) {
        this._timeZone = timeZone;
        super._init();
        this.setEventSource(new Calendar.EmptyEventSource());
    }

    _rebuildCalendar() {
        super._rebuildCalendar();
        this._markToday();
    }

    _update() {
        super._update();
        const today = localDateInZone(new Date(), this._timeZone);
        if (this._selectedDate.getFullYear() === today.getFullYear())
            this._monthLabel.text = new Intl.DateTimeFormat('en-US', {month: 'long'}).format(this._selectedDate);
        else
            this._monthLabel.text = new Intl.DateTimeFormat('en-US', {month: 'long', year: 'numeric'}).format(this._selectedDate);
        this._markToday();
    }

    _markToday() {
        if (!this._buttons)
            return;
        const today = localDateInZone(new Date(), this._timeZone);
        for (const button of this._buttons) {
            button.remove_style_class_name('calendar-today');
            if (button._date.getTime() === today.getTime()) {
                button.add_style_class_name('calendar-today');
                button.remove_style_class_name('calendar-other-month');
            }
        }
    }
});

export default class WorldCalendarExtension extends Extension {
    enable() {
        this._screenShield = Main.screenShield;
        this._originalEnsureUnlockDialog = this._screenShield._ensureUnlockDialog;
        this._ensureUnlockDialog = (...args) => {
            const result = this._originalEnsureUnlockDialog.apply(this._screenShield, args);
            if (result) {
                this._setupUnlockDialog(this._screenShield._dialog);
                this._showPasswordImmediately(this._screenShield._dialog);
            }
            return result;
        };
        this._screenShield._ensureUnlockDialog = this._ensureUnlockDialog;
        this._originalResetLockScreen = this._screenShield._resetLockScreen;
        this._resetLockScreen = params => {
            const result = this._originalResetLockScreen.call(this._screenShield, {
                ...params,
                animateLockScreen: false,
                fadeToBlack: false,
            });
            this._showPasswordImmediately(this._screenShield._dialog);
            return result;
        };
        this._screenShield._resetLockScreen = this._resetLockScreen;
        this._setupUnlockDialog(this._screenShield._dialog);

        this._dateMenu = Main.panel.statusArea.dateMenu;
        const menu = this._dateMenu;

        this._originalClock = menu._clockDisplay;
        this._originalClock.hide();
        this._panelClock = new St.Label({style_class: 'clock world-calendar-panel-clock'});
        this._panelClock.clutter_text.y_align = Clutter.ActorAlign.CENTER;
        this._originalClock.get_parent().insert_child_above(this._panelClock, this._originalClock);
        menu.label_actor = this._panelClock;

        const localHeading = new St.Label({
            text: 'US · Los Angeles',
            style_class: 'world-calendar-city',
        });
        menu._date.child.insert_child_at_index(localHeading, 0);
        this._localHeading = localHeading;

        const calendarArea = menu._calendar.get_parent().get_parent();
        this._columns = [];
        for (const zone of ZONES.slice(1)) {
            const column = new St.BoxLayout({
                orientation: Clutter.Orientation.VERTICAL,
                style_class: 'datemenu-calendar-column world-calendar-column',
            });
            const city = new St.Label({
                text: `${zone.short} · ${zone.city}`,
                style_class: 'world-calendar-city',
            });
            const weekday = new St.Label({style_class: 'world-calendar-weekday'});
            const date = new St.Label({style_class: 'world-calendar-date'});
            const time = new St.Label({style_class: 'world-calendar-time'});
            const calendar = new ZonedCalendar(zone.timeZone);
            column.add_child(city);
            column.add_child(weekday);
            column.add_child(date);
            column.add_child(time);
            column.add_child(calendar);
            calendarArea.add_child(column);
            this._columns.push({zone, column, calendar, weekday, date, time});
        }

        this._openId = menu.menu.connect('open-state-changed', (_popup, open) => {
            if (open)
                this._update(true);
        });
        this._timerId = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 15, () => {
            this._update(false);
            return GLib.SOURCE_CONTINUE;
        });
        this._update(true);
    }

    _update(resetCalendars) {
        const now = new Date();
        this._panelClock.text = ZONES.map(zone => zoneText(now, zone)).join('  ·  ');
        this._updateLockTimes(now);
        for (const {zone, calendar, weekday, date, time} of this._columns) {
            const current = localDateInZone(now, zone.timeZone);
            const previous = calendar._zonedToday;
            if (resetCalendars || !previous || previous.getTime() !== current.getTime()) {
                calendar._zonedToday = current;
                calendar.setDate(current);
                calendar._rebuildCalendar();
                calendar._update();
            }
            weekday.text = new Intl.DateTimeFormat('en-US', {
                timeZone: zone.timeZone, weekday: 'long',
            }).format(now);
            date.text = new Intl.DateTimeFormat('en-US', {
                timeZone: zone.timeZone, month: 'long', day: 'numeric', year: 'numeric',
            }).format(now);
            time.text = new Intl.DateTimeFormat('en-US', {
                timeZone: zone.timeZone, hour: '2-digit', minute: '2-digit',
                hourCycle: 'h23',
            }).format(now);
        }
    }

    _setupUnlockDialog(dialog) {
        if (!dialog || this._lockDialog === dialog)
            return;

        this._lockDialog = dialog;
        this._lockClockLabels = ZONES.map(zone => {
            const label = new St.Label({
                style_class: 'world-calendar-lock-clock',
                x_align: Clutter.ActorAlign.CENTER,
            });
            dialog._clock.insert_child_below(label, dialog._hint);
            return label;
        });
        dialog._clock._time.hide();
        dialog._clock._date.hide();

        this._promptTimes = new St.Label({
            style_class: 'world-calendar-lock-prompt-times',
            x_align: Clutter.ActorAlign.CENTER,
        });
        dialog._promptBox.add_child(this._promptTimes);
        this._lockDestroyedId = dialog.connect('destroy', () => {
            this._lockDialog = null;
            this._lockClockLabels = null;
            this._promptTimes = null;
            this._lockDestroyedId = 0;
        });
        this._updateLockTimes(new Date());
        this._showPasswordImmediately(dialog);
    }

    _showPasswordImmediately(dialog) {
        if (!dialog || dialog !== this._lockDialog)
            return;

        dialog._showPrompt();
        dialog._adjustment.remove_transition('value');
        dialog._adjustment.value = 1;

        const prompt = dialog._authPrompt;
        if (prompt) {
            // Password authentication may still be starting. Let typing begin
            // while GNOME waits for the verifier's first question.
            prompt.startPreemptiveInput();
            prompt._entryArea.show();
            prompt._entry.grab_key_focus();
        }
    }

    _updateLockTimes(now) {
        if (!this._lockClockLabels)
            return;
        const lines = ZONES.map(zone => zoneText(now, zone));
        this._lockClockLabels.forEach((label, index) => {
            label.text = lines[index];
        });
        this._promptTimes.text = lines.join('\n');
    }

    disable() {
        if (this._screenShield._ensureUnlockDialog === this._ensureUnlockDialog)
            this._screenShield._ensureUnlockDialog = this._originalEnsureUnlockDialog;
        if (this._screenShield._resetLockScreen === this._resetLockScreen)
            this._screenShield._resetLockScreen = this._originalResetLockScreen;
        if (this._lockDialog) {
            this._lockDialog.disconnect(this._lockDestroyedId);
            this._lockDialog._clock._time.show();
            this._lockDialog._clock._date.show();
            this._lockClockLabels.forEach(label => label.destroy());
            this._promptTimes.destroy();
        }
        GLib.source_remove(this._timerId);
        this._dateMenu.menu.disconnect(this._openId);
        for (const {column} of this._columns)
            column.destroy();
        this._localHeading.destroy();
        this._dateMenu.label_actor = this._originalClock;
        this._panelClock.destroy();
        this._originalClock.show();
        this._columns = null;
        this._dateMenu = null;
    }
}
