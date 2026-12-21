use HMDA
go


-- Number and Percentages of actions for every action type 
create or Alter view vw_actions_percentages as
	with  actions_table as (
		select count(*) as No_of_actions , action_taken ,
			case
				when action_taken = '1' then 'Loan originated'
				when action_taken = '2' then 'Application approved but not accepted'
				when action_taken = '3' then 'Application denied'
				when action_taken = '4' then 'Application withdrawn by applicant'
				when action_taken = '5' then 'File closed for incompleteness'
				when action_taken = '6' then 'Loan purchased by the institution'
				when action_taken = '7' then 'Preapproval request denied'
				when action_taken = '8' then 'Preapproval request approved but not accepted'
			end as actions
		from stg_hmda 
		group by action_taken 

		) select No_of_actions as record_count,
		cast(Round((No_of_actions * 100.0) / sum(No_of_actions) over(),2) as decimal(10, 2)) as pct_of_total,
		action_taken ,actions as action_name
		from actions_table
		
		go



---
create or Alter view vw_actions_by_state_year as
	select count(*) as record_count , action_taken ,cast(activity_year as smallint) as activity_year,state_code,
		case
			when action_taken = '1' then 'Loan originated'
			when action_taken = '2' then 'Application approved but not accepted'
			when action_taken = '3' then 'Application denied'
			when action_taken = '4' then 'Application withdrawn by applicant'
			when action_taken = '5' then 'File closed for incompleteness'
			when action_taken = '6' then 'Loan purchased by the institution'
			when action_taken = '7' then 'Preapproval request denied'
			when action_taken = '8' then 'Preapproval request approved but not accepted'
		end as action_name
	from stg_hmda 
	group by action_taken ,activity_year ,state_code
	
	go
---
create or Alter view vw_denial_rate_by_state_year as
with total_actions as(
select state_code,cast (activity_year as smallint) as activity_year,
	count(case when action_taken in ('1','2','3') then 1 end) as decided_count,
	count(case when action_taken = '3' then 1 end) as denied_count
from stg_hmda
group by state_code,activity_year

		) select *,CAST((denied_count * 100.0) / decided_count as decimal(10,2)) as denial_rate_pct
			from total_actions
			
		go	

----



create or Alter view vw_avg_interest_by_state_year as
with interest_num as (
	select cast (activity_year as smallint) as activity_year
		,action_taken,state_code,TRY_CAST(TRIM(interest_rate) as decimal(10,2)) as interest_rate_num
	from stg_hmda
),interest_filter as(
	select activity_year,action_taken,state_code,interest_rate_num
	from interest_num
	where action_taken = '1' and interest_rate_num > 0 and interest_rate_num <= 15
) select activity_year,state_code,
		cast(AVG(interest_rate_num) as decimal(10,2)) as avg_interest_rate,
		count(action_taken) as loan_count
	from interest_filter
	group by state_code,activity_year

go
	
select * from vw_actions_by_state_year

go

select * from vw_actions_percentages

go
	
select * from vw_avg_interest_by_state_year order by state_code,activity_year

go

select * from vw_denial_rate_by_state_year order by state_code,activity_year

go

-- All actions records

create or Alter view vw_all_actions_by_state_year as
	select activity_year,state_code,sum(record_count) as record_count,
		sum(case when action_taken in ('1') then record_count else 0 end) as originated_count,
		sum(case when action_taken in ('2') then record_count else 0 end) as approved_but_not_accepted_count,
		sum(case when action_taken in ('3') then record_count else 0 end) as denied_count,
		sum(case when action_taken in ('4') then record_count else 0 end) as withdrawn_by_applicant_count,
		sum(case when action_taken in ('5') then record_count else 0 end) as incompleteness_count,
		sum(case when action_taken in ('6') then record_count else 0 end) as purchased_by_the_institution_count,
		sum(case when action_taken in ('7') then record_count else 0 end) as preapproval_denied_count,
		sum(case when action_taken in ('8') then record_count else 0 end) as preapproval_approved_not_accepted_count
	from vw_actions_by_state_year
	group by state_code ,activity_year

	go

-- All records and ratios

create or Alter view vw_state_year_summary as

	select aa.state_code,aa.activity_year,aa.record_count,aa.originated_count,aa.approved_but_not_accepted_count,aa.denied_count,
			aa.withdrawn_by_applicant_count,aa.incompleteness_count,aa.purchased_by_the_institution_count,
			aa.preapproval_denied_count,aa.preapproval_approved_not_accepted_count,
			av.avg_interest_rate,av.loan_count,
			da.decided_count,da.denial_rate_pct
	from vw_all_actions_by_state_year as aa
	 join vw_avg_interest_by_state_year as av 
	on aa.activity_year = av.activity_year and aa.state_code =av.state_code
	 join vw_denial_rate_by_state_year as da
	on aa.activity_year = da.activity_year and aa.state_code =da.state_code


	select * from vw_state_year_summary