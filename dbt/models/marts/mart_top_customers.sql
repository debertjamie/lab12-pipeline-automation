-- Part E.4: customers ranked by total spending.
select
    c.customer_id,
    c.customer_name,
    c.region,
    count(*)            as orders,
    sum(f.total_amount) as total_spent,
    rank() over (order by sum(f.total_amount) desc) as spending_rank
from {{ ref('fact_sales') }}   f
join {{ ref('dim_customer') }} c on f.customer_id = c.customer_id
group by c.customer_id, c.customer_name, c.region
order by spending_rank
