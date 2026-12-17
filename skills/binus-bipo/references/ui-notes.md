# BiPo screens as last seen

These are hints, not instructions. They describe BiPo employee self-service as it looked in **version 1.26.48.x** (shown at the bottom of the side menu). When the version differs, or a label below isn't on the page, find the item by its purpose and check it, as the skill's ground rules say. When you find a difference, tell the user so they can propose an update to this file.

## Sign-in

- The main address opens a login page with a Login ID and a password field. The user signs in.
- Opening an inner self-service page before signing in showed a generic error page ("Oops! Something went wrong") instead of the login page. Opening the main address fixed it.
- After sign-in, the self-service home opened with a side menu: Home, Calendar, Leave, Attendance, Payroll, Appraisal, Personnel Info.

## Leave menu

| Purpose | Label last seen |
|---|---|
| Apply leave | Leave > Apply Leave |
| The user's applications with dates and submission date | Leave > Leave Record |
| Balance, taken and pending per type | Leave > Leave Status |
| Annual leave report | Leave > Report > Annual Leave Status (opens a report in a new window, which some browser tools block) |

## Apply Leave form

- A leave type dropdown at the top. Types last seen: Personal Leave, Unpaid Leave, Marriage Leave, three bereavement types, Employee's exam day, Employee's Graduation Day, Sick Leave. There was no type named "Annual Leave"; regular leave in past records used Personal Leave. Confirm with the user's own Leave Record.
- After a type is chosen, a Leave Detail panel shows Status (Taken, Pending Approval, Balance) and Approval (level and approver name).
- Fields: Leave Start and Leave End (date pickers with a calendar, format dd/mm/yyyy), Leave Days (read-only, calculated), Attachment, Remarks.
- Choosing a start date filled the end date with the same day.
- A **Calculate Days** button fills Leave Days and adds a Details table (date with day name, shift, days). Only then did **Save Draft** and **Submit** appear.
- After Submit, a "Loading" indicator stayed on the page for more than 20 seconds while the request was still being processed. The application was already in Leave Record when checked from another tab.

## Leave Record

- Columns: Leave, Date Start, Date End, Date Submit, Taken, Unit Type, Status.
- Status was shown by colour, with a legend (Pending Submission, Pending Approval, Approved, Rejected, Withdrawn, Canceled, and cancellation states), not as text in the row.

## Leave Status

- One row per leave type with columns including Earned, Taken, Balance and Pending Approval. Pending Approval rose by the days submitted while Balance stayed the same, so Balance did not subtract pending days. Approved days presumably move to Taken and reduce Balance; that wasn't observed.
