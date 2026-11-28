<?php

namespace Modules\LoanManagement\Entities;

use Illuminate\Database\Eloquent\Model;

class LoanFeedMedia extends Model
{
    protected $connection = 'mysql_feed';
    protected $table = 'loan_feed_media';

    protected $fillable = [
        'post_id',
        'media_type',
        'storage_provider',
        'storage_key',
        'thumbnail_key',
        'hls_manifest_key',
        'width',
        'height',
        'duration_seconds',
        'sort_order',
    ];
}
