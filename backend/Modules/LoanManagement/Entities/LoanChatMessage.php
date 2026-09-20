<?php

namespace Modules\LoanManagement\Entities;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class LoanChatMessage extends Model
{
    use SoftDeletes;

    protected $connection = 'mysql_loan';
    protected $table = 'loan_chat_messages';

    protected $fillable = [
        'thread_id',
        'sender_type',
        'sender_id',
        'sender_name_snapshot',
        'message',
        'message_type',
        'file_id',
        'file_url',
        'file_name',
        'file_mime',
        'file_size',
        'audio_duration_seconds',
        'latitude',
        'longitude',
        'location_address',
        'is_read',
        'read_at',
        'metadata',
    ];

    protected $casts = [
        'is_read' => 'boolean',
        'read_at' => 'datetime',
        'metadata' => 'array',
    ];

    public function thread(): BelongsTo
    {
        return $this->belongsTo(LoanChatThread::class, 'thread_id');
    }
}

