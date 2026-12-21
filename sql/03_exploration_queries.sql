use HMDA
go
-- Checking number of rows compared by python
select count(*) as records , state_code , activity_year 
from stg_hmda  
group by state_code ,activity_year 
order by state_code ,activity_year

go

select top(5) * from stg_hmda

go

-- Diff and Percentages between 2021 and 2023
with diff_record as (
	select state_code,count(case when activity_year = '2021' then 1 end) as record_2021 ,
			COUNT(case when activity_year = '2023' then 1 end) as record_2023
	from stg_hmda
	group by state_code
) select *, CAST((record_2021 - record_2023) * 100.0 / record_2021 AS DECIMAL(5,1))  as diff_percentages
	from diff_record

	go

select COUNT(*),interest_rate 
from stg_hmda 
where action_taken='1' 
group by interest_rate 
order by interest_rate desc

go