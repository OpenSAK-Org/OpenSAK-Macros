# User Guide: Reset Corrected Coordinates (`reset-corrected-coords.lua`)

**Author:** GeePa  
**Version:** 1.0  
**Target Platform:** OpenSAK (Requires API v3+)  
**Description:** Delete corrected coordinates from all caches in the current filter. Converted from GSAK macro ResetCorrectedCoords.gsk by Kai Team

---

## 1. Overview

The **Reset Corrected Coordinates** macro bulk-removes corrected coordinates from geocaches in the **currently active filter** in OpenSAK, restoring caches to their original posted coordinates and reporting how many were cleared and how long it took.

---

## 2. Requirements & Permissions

* **OpenSAK Version:** Requires **API Version 3** or higher.
* **Database Permissions:** Requires **`write`** permission to clear corrected coordinates.
* **Active Filter:** Evaluates only caches in the current OpenSAK filter.

---

## 3. How to Use the Macro

1. **Set Your Filter:** Filter your OpenSAK database to the caches you want to reset.
   > ⚠️ **Warning:** If no filter is applied, the macro evaluates **all** caches in the current database.

2. **Run the Macro:** Launch `reset-corrected-coords.lua` from OpenSAK.
   * If **no** filtered caches have corrected coordinates, a message appears (*"No caches in the current filter have corrected coordinates."*) and the macro exits immediately.

3. **Confirm Action:** If one or more matching caches are found, a confirmation prompt shows the exact count:
   > *"Are you sure? This will clear all \<N\> corrected coordinates in the current filter!"*

4. **Monitor & Review Results:**
   * Select **Yes** to proceed or **No/Cancel** to exit without changes.
   * During execution, a progress dialog shows progress and the current cache code (`Removing corrected coordinates on: <code>`). Canceling the progress dialog stops the loop at the current item (`i`) and commits processed items.
   * Upon completion, a **"Completed"** message displays:
     `"<count> caches had their corrected coordinates cleared in <elapsed_time> seconds."`

---

## 4. Execution Flow

```
                [ Launch Macro ]
                       │
                       ▼
         [ Collect Filtered Caches with ]
         [    `c.corrected` Enabled   ]
                       │
                 ┌─────┴─────┐
              (None / 0)  (1 or more)
                 │           │
                 ▼           ▼
          [ Show Info & ] [ Confirmation Prompt ]
          [    Exit     ] [  with Exact Count   ]
                             │
                    ┌────────┴────────┐
                 (Cancel)         (Yes)
                    │               │
                    ▼               ▼
                 [ Exit ]  [ Start Timer & Begin ]
                           [ Database Transaction ]
                                    │
                                    ▼
                           [ Open Progress Bar ]
                                    │
                                    ▼
                        For each `code` in list:
                        • `opensak.clear_corrected(code)`
                        • Update progress (`i`, `code`)
                        • Break if canceled (`n = i`)
                                    │
                                    ▼
                        [ Close Progress Bar & ]
                        [  Commit Transaction  ]
                                    │
                                    ▼
                        [ Show "Completed" Popup ]
                        [ with Count & Seconds   ]
```

---

## 5. Technical Implementation & Performance

* **Pre-Scan Filtering:** Queries `opensak.caches{ fields = {"corrected"} }` upfront to build a list of matching cache codes before starting a transaction.
* **Transactional Processing:** Runs `opensak.clear_corrected(code)` inside `opensak.transaction(...)` for speed and atomic database updates.
* **Progress & Cancellation:** Uses `opensak.progress(...)` to display per-cache status and supports early exit if `p:update(...)` returns false, recording the number of items reached (`n`).
* **Timing:** Measures total runtime in whole seconds via `os.time()`.