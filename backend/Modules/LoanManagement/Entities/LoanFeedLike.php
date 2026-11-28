<?php

namespace Modules\LoanManagement\Entities;

use Illuminate\Database\Eloquent\Model;

class LoanFeedLike extends Model
{
    protected $connection = 'mysql_feed';
    protected $table = 'loan_feed_reactions';

    protected $fillable = [
        'post_id',
        'actor_type',
        'actor_id',
        'reaction_type',
    ];
}
