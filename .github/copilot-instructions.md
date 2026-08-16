---
name: tolet-app-coding
description: "Workspace configuration for tolet_app Flutter project. Optimizes Copilot Chat for Dart/Flutter development with Firebase integration, best practices for mobile development, and project-specific patterns."
---

# Copilot Chat Configuration for ToLet App

## Project Context

**Project**: tolet_app (Flutter Mobile Application)
**Language**: Dart
**Key Technologies**: 
- Flutter framework
- Firebase (Firestore, Authentication)
- Cloudinary (image hosting)
- Image Picker
- URL Launcher

**Architecture**: 
- MVVM-style with screens, models, services, widgets, and theme management
- Cloud-based backend with Firebase
- Custom services for Cloudinary integration

## Coding Preferences

### Dart/Flutter Best Practices
- Use meaningful variable and function names following camelCase convention
- Prefer composition over inheritance
- Use const constructors where possible for performance
- Implement proper error handling with try-catch blocks
- Always dispose of resources (streams, controllers, etc.)
- Use async/await over .then() chains for readability

### Code Organization
- Keep widgets focused and single-purpose
- Extract reusable widgets to separate files
- Place business logic in services, not widgets
- Use models for data structures with proper serialization/deserialization
- Keep theme colors centralized in `theme/app_colors.dart`

### Firebase Patterns
- Use Firestore collections for data persistence
- Implement proper authentication checks before accessing user data
- Use futures and streams appropriately based on use case
- Cache data locally when appropriate to reduce read costs

### UI/UX Guidelines
- Follow Material Design principles
- Ensure responsive layouts for different screen sizes
- Use consistent padding and spacing from theme
- Implement proper loading states and error messages
- Test on both iOS and Android

## Tool Usage Preferences

### File Operations
- Use file reading when analyzing existing code structure
- Use parallel reads for multiple related files to improve efficiency
- Always read context around the target code when editing

### Code Changes
- Use `multi_replace_string_in_file` for multiple changes to different files
- Group related changes in a single operation when possible
- Always include 3-5 lines of context in string replacements
- Prefer semantic changes over regex when clarity is important

### Terminal Operations
- Use sync mode for compilation, testing, and package management
- Use async mode only for long-running processes (servers, watches)
- Always check for errors after building or running tests

## Common Task Patterns

### Adding a New Screen
1. Create model/data structure if needed
2. Create the screen widget
3. Add navigation route in main_navigation.dart
4. Ensure proper state management
5. Test navigation flow

### Working with Firebase
1. Verify authentication state first
2. Use proper error handling for network operations
3. Consider Firestore read/write costs
4. Implement offline-first patterns when appropriate

### Adding Images
1. Use Cloudinary service for uploads
2. Store URLs in Firestore
3. Implement caching for better performance
4. Handle image picker permissions

## Excluded Patterns

Avoid:
- Creating multiple nearly-identical screens
- Putting business logic in UI widgets
- Hard-coding values that should be in constants or theme
- Ignoring error handling in async operations
- Creating deeply nested widget hierarchies

## Code Style Preferences

- Line length: 80-120 characters
- Use trailing commas for better formatting
- Prefer single quotes for strings
- Use private methods (prefixed with `_`) for internal functions
- Use documentation comments (///) for public APIs

## Performance Considerations

- Use const widgets for static UI elements
- Implement efficient list rendering with ListView.builder
- Cache network requests appropriately
- Monitor Firestore read/write operations
- Use StreamBuilder for real-time updates efficiently
