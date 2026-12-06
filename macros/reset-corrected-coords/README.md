# User Guide: Reset Corrected Coordinates (`reset-corrected-coords.lua`)

**Author:** GeePa  
**Version:** 1.0  
**Target Platform:** OpenSAK (Requires API v3+)  
**Description** Delete corrected coordinates from all caches in the current filter. Converted from GSAK macro ResetCorrectedCoords.gsk by Kai Team

---

## 1. Overview

The **Reset Corrected Coordinates** macro provides a quick way to bulk-remove corrected coordinates from geocaches in OpenSAK. 

Instead of opening individual cache details to clear modified coordinates, this macro targets all caches within your **currently active filter** that have corrected coordinates, restores them to their original posted positions, and presents a summary of the action upon completion.

---

## 2. Requirements & Permissions

* **OpenSAK Version:** Requires **API Version 3** or higher.
* **Database Permissions:** Requires **`write`** permission (to clear coordinate overrides in the database).
* **Active Filter:** Operates strictly on the caches currently visible/filtered in your OpenSAK workspace.

---

## 3. How to Use the Macro

1. **Set Your Filter:** Filter your OpenSAK database to display only the caches whose corrected coordinates you wish to reset.
   > ⚠️ **Warning:** If no filter is applied, the macro will evaluate **all** caches in your current database.

2. **Run the Macro:** Execute `reset-corrected-coords.lua` from your OpenSAK macro menu.

3. **Confirm Action:** A prompt will appear asking for confirmation:
   > *"Are you sure? This will clear the corrected coordinates of all caches in the current filter!"*

4. **Review Results:** 
   * Click **Yes** to proceed or **No/Cancel** to abort without making changes.
   * If confirmed, the macro processes the filtered caches within a single database transaction.
   * Upon completion, a message box will display the total number of caches updated and the elapsed execution time (in seconds).

---

## 4. Execution Flow

```
                [ Launch Macro ]
                       │
                       ▼
         [ Confirmation Prompt Triggered ]
                       │
              ┌────────┴────────┐
           (No/Cancel)        (Yes)
              │                 │
              ▼                 ▼
          [ Abort ]    [ Begin Database Transaction ]
                                │
                                ▼
                       [ Iterate Active Filter ]
                                │
                                ▼
                       [ Check `c.corrected` ]
                                │
                       ┌────────┴────────┐
                    (True)            (False)
                       │                 │
                       ▼                 ▼
             [ Clear Corrected Coords ]  [ Skip Cache ]
             [  Increment Count +1  ]
                       │                 │
                       └────────┬────────┘
                                │
                                ▼
                     [ Commit Transaction ]
                                │
                                ▼
                      [ Display Summary Popup ]
```

---

## 5. Technical Implementation & Performance

* **Transactional Processing:** The macro utilizes `opensak.transaction(...)` to execute all coordinate resets in a single database operation. This drastically improves execution speed and ensures database integrity.
* **Filter Safety:** Only fields with active `corrected` status are modified (`c.corrected == true`); original posted coordinates remain untouched.
