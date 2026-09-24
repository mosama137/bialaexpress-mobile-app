# Biala Express - App Store Review Notes

> Submission draft: complete every bracketed field and the preparation checklist before submitting. Review credentials, contact details, and safe test-order arrangements have not been verified. Enter passwords privately in App Store Connect, not in this repository. The final checklist is for the submission team, not the reviewer.

## App Overview

Biala Express provides physical shopping and parcel-delivery services in Biala, Egypt, with additional shipping destinations available through configured routes. The same app serves customers and delivery drivers (captains); the signed-in account determines which interface appears. There is no role-selection switch.

The current on-device Arabic name is **ع السريع بيلا**. The bundle identifier is `com.express.biala`.

## Review Access

Sign-in is required to access customer and driver features. Use the following separate, pre-verified accounts:

| Role | Phone number | Password |
| --- | --- | --- |
| Customer | [CUSTOMER REVIEW PHONE] | [ENTER PRIVATELY IN APP STORE CONNECT] |
| Driver / captain | [DRIVER REVIEW PHONE] | [ENTER PRIVATELY IN APP STORE CONNECT] |

1. On first launch, complete onboarding or tap **تخطي** (Skip).
2. Enter the account phone number in **رقم الهاتف** and password in **كلمة المرور**, then tap **تسجيل الدخول** (Sign In).
3. Phone fields require 11 digits beginning with `01`. Use Western digits (`0-9`), without `+20`, spaces, or punctuation.
4. To change roles, open **حسابي** (My Account), select **تسجيل الخروج** (Log Out), and sign in with the other account.

Normal sign-in with an already-verified account uses a phone number and password without an OTP step. New registration uses a six-digit verification code delivered through WhatsApp; resend becomes available after 60 seconds. Use the supplied verified accounts for the main review flows rather than registering with a personal number. No reviewer OTP bypass is documented.

Registration/password-reset testing access: [PROVIDE AN ACCESSIBLE REVIEW-OWNED NUMBER AND VERIFIED CODE-RETRIEVAL INSTRUCTIONS; CONFIRM THE PASSWORD-RESET DELIVERY CHANNEL].

## Settings and Requirements

- The interface is Arabic, right-to-left, and light-mode only. No device-language change is required, and there is no in-app language selector.
- The current iOS target is iPhone, iOS 15 or later, in portrait orientation.
- An internet connection is required for sign-in, pricing, order creation, and driver updates. Previously cached information may appear offline; reconnect and refresh before testing changes.
- Notification permission is requested at startup. It is not required to sign in or use the order screens. Allow notifications to test delivery updates; permission can also be managed in iOS Settings for the app.
- Addresses are entered manually. Delivery tracking displays order status, not a live GPS map. The app does not request location, camera, microphone, contacts, or photo-library access.

## Test-Order Arrangements

Order confirmation sends a backend request; it is not a local preview or a documented sandbox purchase. Driver actions also update backend records. Test handling must be arranged before submitting or completing orders.

- Approved test pickup and recipient details: [REVIEW-OWNED NAMES, VALID PHONE NUMBERS, AND ADDRESSES].
- Available shipping route and assigned driver offer: [TEST ROUTE / ORDER DETAILS AND HOW TO REPEAT THE TEST].
- Fulfillment and payment handling: [EXPLAIN HOW REVIEW ORDERS ARE IDENTIFIED AND HANDLED, INCLUDING ANY REAL DISPATCH OR PAYMENT CONSEQUENCES].

The flows concern physical goods and delivery, not digital content or subscriptions. There is no in-app card, Apple Pay, or Apple In-App Purchase checkout in these flows. Delivery prices are displayed in Egyptian pounds (**ج.م**). Shopping checkout displays the delivery fee and explains that the captain will contact the customer to confirm the merchandise total before purchasing.

## Customer Testing

### Parcel Shipping

1. From **الرئيسية** (Home), tap **شحن** (Shipping).
2. Choose **شحن داخل مدينة بيلا** (Within Biala) or **شحن خارج مدينة بيلا** (Outside Biala).
3. Enter the supplied sender and recipient details. For internal shipping, enter the recipient address. For external shipping, select an available **المسار** (Route).
4. Choose a parcel type, enter a shipment description, and review the delivery fee. Promo code and collection amount are optional.
5. Using the test-order arrangements above, tap **تأكيد الشحن** (Confirm Shipping). This submits the order and opens order history.

### Shopping Delivery

1. From Home, tap **تسوق** (Shop), then select **سوبرماركت** (Supermarket), for example.
2. Enter a product name, quantity, and unit. Tap **+** to add it to the shopping list, then **أضف للسلة** (Add to Cart).
3. Select **اذهب للسلة** (Go to Cart), or **نعم** (Yes) to continue shopping from another place.
4. In the cart, review items, enter the supplied recipient name, phone, and address, and review the delivery fee. Notes and promo code are optional.
5. Tap **تأكيد الطلب** (Confirm Order) to submit the coordinated test order. This clears the cart and opens order history.

### History and Status

Open **السجل** (History), pull down to refresh, and tap a recent order for its details and status. A pending order offers **إلغاء الطلب** (Cancel Order), followed by **نعم، إلغاء** (Yes, Cancel). Cancellation may no longer be available after driver acceptance. Refresh history and reopen details after driver actions to check the updated state.

## Driver Testing

1. Sign in with the driver review account. On Home, change **غير متاح** (Unavailable) to **متاح** (Available).
2. Under **فرص التوصيل الجديدة** (New Delivery Opportunities), tap **قبول** (Accept) on the arranged test offer. Pull down to refresh if needed; automatic polling occurs every 30 seconds. Offers depend on backend assignment.
3. Once an order is active, the availability switch is locked. Open **عرض تفاصيل الطلب** (View Order Details).
4. For shopping, use **تأكيد التجميع** (Confirm Collection) for each place and confirm the dialog. Once every place is collected, tap **تم تجميع الطلب** (Order Collected), then **توصيل الطلب** (Deliver Order), and confirm with **تم التسليم** (Delivered).
5. For shipping, use the details-screen action **تم التسليم للعميل** (Delivered to Customer) for internal shipping or **تم التسليم للمكتب** (Delivered to Office) for external shipping, then confirm. External office handoff is distinct from final customer delivery.
6. Open **الاجمالي** (Totals) to inspect order counts and delivery-cost totals for today, yesterday, and this week. Pull down to refresh. This is a summary screen, not a withdrawal or payout screen.

Only perform collection, handoff, and delivery confirmations for the coordinated review orders.

## Account, Privacy, and Support

- Both roles: **حسابي** (My Account) provides name editing and **تغيير كلمة المرور** (Change Password). Password changes use a verification-code flow.
- Account deletion: **حسابي** > **حذف الحساب** (Delete Account) > **حذف نهائي** (Permanently Delete). Confirmation sends an account-deletion request; on success the app returns to sign-in. Test this last, because the deleted account will no longer provide review access.
- The registration screen's **سياسة الخصوصية** (Privacy Policy) link opens `https://3lasreabiala.vercel.app/privacy` in an in-app browser.
- The customer account screen includes **خدمة العملاء** (Customer Service), with phone and WhatsApp actions. These launch external services, not an in-app chat.
- App Review contact: [NAME], [EMAIL], [PHONE WITH COUNTRY CODE], [AVAILABILITY AND TIME ZONE].

## Submission Preparation - Internal Only

- [ ] Replace every bracketed field. Enter verified, non-expiring customer and enabled driver credentials privately in App Store Connect and test both in the submitted build.
- [ ] Ensure reviewers can access verification codes when testing registration or password reset; do not provide an invented fixed OTP or unsupported bypass.
- [ ] Prepare review-owned recipient data, active pricing, a usable external route, and repeatable driver offers. Confirm and document fulfillment/payment handling so reviewers can safely test the complete lifecycle.
- [ ] Keep the backend available throughout review and verify that maintenance or version-update gates do not block the submitted build.
- [ ] Verify notifications on the distribution build, the privacy-policy URL, the customer-service contact, and the App Review contact information.
- [ ] Verify App Store Connect privacy disclosures against actual backend and SDK behavior, including manually entered physical addresses. The app's privacy manifest no longer declares precise-location collection; manual addresses must not be described as GPS tracking.
- [ ] Verify account deletion and prepare replacement review access in case the reviewer deletes an account.
- [ ] Confirm that the submitted build and listing use the intended Biala Express branding; the current device display name is Arabic.
- [ ] Remove this internal checklist and draft notice from reviewer-facing submission text. These notes were prepared from source inspection, not a live-device or backend acceptance test.
