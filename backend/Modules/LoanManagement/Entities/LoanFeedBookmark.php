<?php

namespace Modules\LoanManagement\Entities;

use Illuminate\Database\Eloquent\Model;

class LoanFeedBookmark extends Model
{
    protected $connection = 'mysql_feed';
    protected $table = 'loan_feed_bookmarks';

    protected $fillable = ['post_id', 'actor_type', 'actor_id'];
}
