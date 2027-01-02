-- Selective quality improvements to three definition-only Advanced School Practice items.
-- Existing question IDs are retained so saved attempts and set references remain stable.
-- This migration intentionally changes only the question text, options, key and explanation.

begin;

update public.past_questions set
 question_text = 'A community dedicates a commercial building permanently as a waqf. The deed requires that the building itself be preserved while rental income funds scholarships. Which feature makes this arrangement a waqf rather than an ordinary donation?',
 option_a = 'The endowed asset is retained while its benefits are directed to a continuing approved purpose',
 option_b = 'The building is sold immediately and the proceeds are divided among the donors',
 option_c = 'The donor may withdraw the building whenever market prices rise',
 option_d = 'The rental income must be distributed only to the donor''s relatives',
 correct_option = 'A',
 explanation = 'A waqf generally dedicates an asset for a continuing charitable or public-benefit purpose. The asset is preserved or its use restricted while its benefits are applied to the stated purpose, subject to the relevant legal rules.'
where id = '9ee3994c-3eb9-4dbe-a82e-7cb90f4d420b' and difficulty = 'Advanced';

update public.past_questions set
 question_text = 'Two qualified Muslim jurists examine the same legal question but reach different rulings because they apply distinct recognised methods of interpreting and weighing Islamic legal evidence. Which concept best explains the organised tradition behind each method?',
 option_a = 'A madhhab, or school of Islamic jurisprudence with an established legal methodology',
 option_b = 'A new chapter added to the Qur''an by later scholars',
 option_c = 'A replacement for the primary sources of Islamic law',
 option_d = 'A rule that requires every jurist to reach identical conclusions',
 correct_option = 'A',
 explanation = 'A madhhab is a recognised school of Islamic jurisprudence. It develops and applies methods for interpreting legal evidence; differences between schools do not mean that primary sources are replaced.'
where id = '4114f621-42fa-4e01-a131-a9d679fa4de1' and difficulty = 'Advanced';

update public.past_questions set
 question_text = 'A Nigerian household regularly receives money from a relative working abroad. In balance-of-payments accounting, how is this personal transfer generally recorded when it is not payment for goods, services or an investment?',
 option_a = 'As an export of manufactured goods',
 option_b = 'As a secondary-income transfer in the current account',
 option_c = 'As foreign direct investment in a Nigerian company',
 option_d = 'As a payment for imported machinery',
 correct_option = 'B',
 explanation = 'Personal remittances are generally recorded as current transfers (secondary income) in the balance of payments when they are not consideration for a good, service or investment. They can support household income and foreign-exchange receipts.'
where id = 'cccd46a3-2426-4418-b043-6420f6aae37d' and difficulty = 'Advanced';

commit;
