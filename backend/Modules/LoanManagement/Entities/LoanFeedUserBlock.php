<?php

namespace Modules\LoanManagement\Entities;

use Illuminate\Database\Eloquent\Model;

class LoanFeedUserBlock extends Model
{
    protected $connection = 'mysql_feed';
    protected $table = 'loan_feed_user_blocks';

    protected $fillable = ['blocker_type', 'blocker_id', 'blocked_type', 'blocked_id'];
}
