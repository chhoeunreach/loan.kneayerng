<?php

namespace Modules\LoanManagement\Entities;

use Illuminate\Database\Eloquent\Model;

class LoanFeedReport extends Model
{
    protected $connection = 'mysql_feed';
    protected $table = 'loan_feed_reports';

    protected $fillable = [
        'target_type',
        'target_id',
        'reporter_type',
        'reporter_id',
        'reason',
        'details',
        'status',
    ];
}
