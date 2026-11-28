<?php

namespace Modules\LoanManagement\Entities;

use Illuminate\Database\Eloquent\Model;

class LoanFeedFollow extends Model
{
    protected $connection = 'mysql_feed';
    protected $table = 'loan_feed_follows';

    protected $fillable = ['follower_customer_id', 'target_type', 'target_id'];
}
