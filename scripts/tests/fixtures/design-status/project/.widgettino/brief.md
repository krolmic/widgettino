# Habitual

<!-- Written by /widgettino:brief from templates/brief.md. The design and implement commands read the sections below by their headings and in this order, each screen as a ### block headed by its snake_case id, and the screen and brand fields by their labels. Keep headings, labels and order when you edit this file. -->

## One-liner

A habit tracker that helps people build small daily routines and keep their streaks.

## Users

- People who want to build a few daily habits and see their progress at a glance.

## Platforms

- iOS and Android phones, portrait.

## Core flows

1. Check today's habits: open the app, see every habit with its streak.
2. Add a habit: tap add, name the habit, save it.
3. Review a habit: tap a habit, see its streak and history.

## Screen inventory

### habits_list

- Name: Habits
- Purpose: Shows every habit with today's status and streak.
- Key content: habit name, current streak, add button
- Entry points: App start; back from `habit_detail` and `habit_create`
- Route: `/habits`
- States: loading, empty, filled, error

### habit_detail

- Name: Habit
- Purpose: Shows one habit's streak and recent history.
- Key content: habit name, current streak, last 30 days
- Entry points: Tap a habit in `habits_list`
- Route: `/habits/:id`
- States: default, loading

### habit_create

- Name: New habit
- Purpose: Creates a habit from a name.
- Key content: name field, save button
- Entry points: Tap the add button in `habits_list`
- Route: `/habits/new`
- States: default, invalid

## Brand inputs

- Colors: primary #2F7D5B (calm green), accent #F2A541 (warm amber)
- Font: Inter
- Tone: calm, encouraging, focused
- References: Streaks, Apple Reminders

## Constraints

- Light and dark mode.
- Touch targets at least 48 dp.

## Out of scope

- Accounts and sync.
- Reminders and notifications.
