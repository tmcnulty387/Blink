# Scratchpad

The goal is to implement a way to utilize Blink to set a 3-finger down gesture to toggle a scratchpad workspace.

The plan is to add another section to the bottom of Gestures, which will be called "Custom Gestures"

This section will contain a toggle, similar to the "Allow repeated swipe direction", including the Beta flag.

When "Use custom gestures" is enabled, 8 boxes will appear below. When set, 1 box could be for example:
3-finger swipe down |  Scratchpad

What scratchpad does is it switches to the last workspace, and then when triggered again switches to the previous workspace

For example, let's say I have 5 active workspaces, with the current workspace being 2

1 _2_ 3 4 5

When I trigger Scratchpad, I switch to workspace 5

1 2 3 4 _5_

The previous workspace, workspace 2 is saved to memory, so when I trigger Scratchpad again I switch back to workspace 2.

1 _2_ 3 4 5

Let's say I trigger Scratchpad again, going back to 5. But this time, I move to a different workspace without triggering Scratchpad, in this case ws 4.

1 2 3 4 _5_
1 2 3 _4_ 5

Then, Scratchpad is no longer active and triggering it again will bring me to workspace 5, not workspace 2.
Changing workspaces from the Scratchpad workspace invalidates the scratchpad return.

## Immediate Plan

To simplify, we will just implement a Scratchpad