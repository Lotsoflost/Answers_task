/*1. Rank countries by the percentage of correct answers in each programming language. In your result set only includes countries
  that have 10 or more developers in each language and only include languages where there were 100 or more answers in each country.
  Order the results by programming language name and percentage of correct answers with the highest percentage at the top.
 */

-- creating the cte to join both tables, calculating the number of correct answers assuming that correct is >= 70 as score
with CTE_PREPARE as (select answer_id,
       a.user_id,
       question_id,
       language,
       score,
       case when score >= 70 then 1 else 0 end as is_correct,
       start_at,
       submitted_at,
       country_code,
       country_name,
       location,
       location_fullname
from answer a

join developer d on a.user_id = d.user_id)
--filtering the result
, CTE_SELECTED as (select country_name, language, sum(is_correct) correct_answers, count(is_correct) all_answers, count(distinct user_id) num_of_dev
from CTE_PREPARE
group by country_name, language
having count(distinct user_id) >=10 and count(is_correct) >=100)
--calculating the percentage of correct answers
, СTE_PERCENT as (select country_name,
       language,
       correct_answers,
       all_answers,
       round(correct_answers::numeric / NULLIF(all_answers, 0) * 100, 2) as ratio

from CTE_SELECTED)
--adding rank
, CTE_Ranked as (select country_name,
       language,
       correct_answers,
       all_answers,
       ratio,
       rank() over (partition by language order by ratio desc) rn
       from СTE_PERCENT)
--final select with the result
select * from CTE_RANKED order by language, ratio desc


/*2. Is it fair to say that a developer ends their engagement with answering questions on the platform
  if they get the last question that they answer incorrectly? Please provide your SQL to show how you
  drew your conclusion. Your answer should not just be a yes or no!!
 */
 -- creating the cte to calculate the number of correct answers assuming that correct is >= 70 as score

 with CTE_PREPARE as (select
       user_id,
       case when score >= 70 then 1 else 0 end as is_correct,
       start_at,
       submitted_at
from answer)
-- finding the next answer for each row
, CTE_LEAD as(select user_id,
       is_correct,
       submitted_at
     , LEAD(is_correct, 1) OVER (partition by user_id ORDER BY submitted_at) AS next_is_correct
from CTE_PREPARE order by user_id, submitted_at)
-- counting if developers continue to solve questions after failure
, CTE_COMPARE as (select user_id,
       is_correct,
       submitted_at,
       next_is_correct,
       case when is_correct  = 0 and next_is_correct is not null then 1 else 0 end as continue_after_fail
from CTE_LEAD)
-- detecting continuing and giving up developers
, CTE_PER_USER as (select user_id, sum(continue_after_fail) cnt_continue from CTE_COMPARE
group by user_id)

-- comparing two groups
, CTE_COLLECTED as (select COUNT(*) AS gave_up, continued
   from CTE_PER_USER
   join (select COUNT(*) as continued from CTE_PER_USER where cnt_continue > 0 ) on true
  where cnt_continue = 0
group by continued)
-- the final select returns the ratio of developers who gave up after the first failure
-- if the ratio is greater than 50 %, than the assumption about ending the engagement in
-- answering after the incorrect answer is true.
select round(gave_up::numeric / NULLIF((continued + gave_up), 0) * 100, 2) as ratio
from CTE_COLLECTED


/*3. On the online platform developers have a maximum time to answer questions (4 minutes). The answer table
  shows a timestamp for when the developer starts answering the question and when they submit their answer.
  Find the 10 questions in each language that take developers the longest time to answer.
  There should be a minimum of 10 answers for each of the questions.
 */
-- extracting the time to answer from table
 with  CTE_CALC_TIME as (select
       question_id,
       start_at,
       submitted_at,
       EXTRACT(EPOCH FROM (
    to_timestamp(submitted_at, 'YYYY-MM-DD HH24:MI:SS')
  - to_timestamp(start_at,     'YYYY-MM-DD HH24:MI:SS')
  )) AS duration_sec
from  answer )
-- filtering results, finding average time execution, taking top 5
select question_id,
       round(avg(duration_sec), 2) duration,
       count(*) cnt
from CTE_CALC_TIME
--where duration_sec <= 240 --assume that 4 minutes is the maximum time
group by  question_id
having count(*)  >=10
order by 2 desc limit 10

/*4. Find the 10 questions in each language that are the hardest to answer in terms of having the
  lowest percentage of correct answers. The question should have a minimum of 10 answers.
  And do developers take more time to get a correct answer for the hardest questions
  (again, provide SQL to justify your answer)?
 */

--preparing execution time for each row
with  CTE_CALC_TIME as (select language,
       question_id,
       case when score >= 70 then 1 else 0 end as is_correct,
       EXTRACT(EPOCH FROM (
    to_timestamp(submitted_at, 'YYYY-MM-DD HH24:MI:SS')
  - to_timestamp(start_at,     'YYYY-MM-DD HH24:MI:SS')
  )) AS duration_sec
from  answer )

-- dividing into duration for correct and incorrect answers
, CTE_CORRECT as (select language, question_id,
                         CASE WHEN is_correct = 1 THEN duration_sec END AS duration_correct,
                         CASE WHEN is_correct = 0 THEN duration_sec END AS duration_incorrect,
                         is_correct
                  from CTE_CALC_TIME
)
-- taking average duration for each question, counting correct and all answers, taking only 10+ answers for each question
, CTE_CALCULATED as (select language, question_id,
       avg(duration_correct) duration_correct,
       avg(duration_incorrect) duration_incorrect,
       sum(is_correct) correct_answers,
       count(*) all_answers
from CTE_CORRECT
group by language, question_id
having count(*) >= 10)
-- calculating the correct answers ratio
, CTE_RATIO as (select language, question_id,
       round(correct_answers::numeric / NULLIF(all_answers, 0) * 100, 2) as ratio,
       duration_incorrect,
       duration_correct
from CTE_CALCULATED order by ratio )
-- ranking to take the top 10 complicated questions for each language
, CTE_LIMITED as (select *,
       rank() OVER( order by language,ratio, question_id)as rn
from CTE_RATIO)

-- counting if the correct answer took more time
, CTE_COMPARED as (select language, question_id,
       ratio,
       duration_incorrect,
       duration_correct,
       CASE WHEN duration_correct > duration_incorrect THEN 1 else 0 end as is_correct_longer
from CTE_LIMITED where rn <= 10)

-- adding a column with total correct answers that have taken the longer time amount. If it's greater than 5 * number of languages
-- then the statement about developers have taken more time to get a correct answer is correct
select language, question_id,
       ratio,
       duration_incorrect,
       duration_correct,
       is_correct_longer,
       sum(is_correct_longer) over() as total_correct_longer

from CTE_COMPARED;
