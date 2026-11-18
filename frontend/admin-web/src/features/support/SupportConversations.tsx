import { DataRow, DataTable } from '../../components/DataTable';
import { useCallback, useEffect, useState } from 'react';
import { HubConnectionBuilder } from '@microsoft/signalr';
import { API_BASE, TOKEN_KEY } from '../../api';
import { EmptyState, ErrorBanner, SectionTitle, StatusChip, formatDate, shortId } from '../../components/Common';
import { ChatConversation, supportChatApi } from './supportChatApi';
import { SupportConversationDetail } from './SupportConversationDetail';

const queues = [
  { value: 'new', label: 'Chưa nhận' },
  { value: 'mine', label: 'Của tôi' },
  { value: 'active', label: 'Đang xử lý' },
  { value: 'closed', label: 'Đã kết thúc' },
];

export function SupportConversations() {
  const [enabled, setEnabled] = useState<boolean | null>(null);
  const [queue, setQueue] = useState('new');
  const [items, setItems] = useState<ChatConversation[]>([]);
  const [pages, setPages] = useState(1);
  const [hasMore, setHasMore] = useState(false);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [revision, setRevision] = useState(0);
  const refresh = useCallback(() => setRevision(value => value + 1), []);

  useEffect(() => {
    let cancelled = false;
    async function load() {
      setLoading(true);
      try {
        const config = await supportChatApi.config();
        if (cancelled) return;
        setEnabled(config.enabled);
        const itemsById = new Map<string, ChatConversation>();
        let cursor: { createdAt: string; id: string } | undefined;
        if (config.enabled) {
          for (let index = 0; index < pages; index++) {
            const page = await supportChatApi.list(queue, cursor);
            if (cancelled) return;
            for (const item of page.items) itemsById.set(item.id, item);
            cursor = page.hasMore && page.nextCreatedAt && page.nextId
              ? { createdAt: page.nextCreatedAt, id: page.nextId } : undefined;
            if (!cursor) break;
          }
        } else {
          setSelectedId(null);
        }
        setItems([...itemsById.values()]);
        setHasMore(!!cursor);
        setError('');
      } catch (cause) {
        if (!cancelled) setError(cause instanceof Error ? cause.message : 'Không tải được hàng đợi.');
      } finally {
        if (!cancelled) setLoading(false);
      }
    }
    void load();
    return () => { cancelled = true; };
  }, [queue, pages, revision]);

  useEffect(() => {
    const timer = window.setInterval(refresh, 15_000);
    return () => window.clearInterval(timer);
  }, [refresh]);

  useEffect(() => {
    if (!enabled || !sessionStorage.getItem(TOKEN_KEY)) return;
    let cancelled = false;
    const connection = new HubConnectionBuilder()
      .withUrl(`${API_BASE}/hubs/support-chat`, {
        accessTokenFactory: () => sessionStorage.getItem(TOKEN_KEY) ?? '',
      }).withAutomaticReconnect().build();
    for (const event of ['AdminQueueChanged', 'ConversationChanged', 'MessageCreated']) {
      connection.on(event, () => { if (!cancelled) void refresh(); });
    }
    connection.onreconnected(() => {
      if (cancelled) return;
      if (selectedId) void connection.invoke('JoinConversation', selectedId).catch(() => {});
      void refresh();
    });
    void connection.start().then(async () => {
      if (cancelled) return;
      if (selectedId) await connection.invoke('JoinConversation', selectedId);
      refresh();
    }).catch(() => { /* Polling remains the recovery path. */ });
    return () => { cancelled = true; void connection.stop(); };
  }, [enabled, selectedId, refresh]);

  function changeQueue(value: string) {
    setSelectedId(null);
    setQueue(value);
    setItems([]);
    setPages(1);
    setHasMore(false);
    setLoading(true);
    setError('');
  }

  return <>
    <SectionTitle title="Chat hỗ trợ" description="Tin nhắn được lưu trên máy chủ; danh sách tự đồng bộ mỗi 15 giây."
      action={<button className="secondary" onClick={() => void refresh()}>Làm mới</button>} />
    {error && <ErrorBanner message={error} onRetry={() => void refresh()} />}
    {enabled === false ? <EmptyState title="Chat hỗ trợ đang tắt" description="Tiếp tục xử lý yêu cầu qua ticket." /> : <>
      <section className="filter-bar"><label>Hàng đợi <select value={queue} onChange={event => changeQueue(event.target.value)}>{queues.map(item => <option key={item.value} value={item.value}>{item.label}</option>)}</select></label></section>
      <section className="data-panel">
        {loading && !items.length ? <p>Đang tải hội thoại…</p> : items.length === 0 ?
          <EmptyState title="Chưa có hội thoại" description="Hội thoại mới sẽ xuất hiện tại đây." /> :
          <div className="table-wrap"><DataTable columns={['Chủ đề', 'Người gửi', 'Ngày tạo', 'Trạng thái', 'Chưa đọc', '']}>{items.map(item => <DataRow key={item.id}>
            <td><strong>{item.subject}</strong><small>{shortId(item.id)}</small></td>
            <td>{shortId(item.ownerUserId)}</td><td>{formatDate(item.createdAt)}</td>
            <td><StatusChip value={item.status} /></td><td>{item.unreadCount}</td>
            <td><button className="row-action" onClick={() => setSelectedId(item.id)}>Mở chat</button></td>
          </DataRow>)}</DataTable></div>}
        {hasMore && <button className="secondary" disabled={loading} onClick={() => setPages(value => value + 1)}>Tải thêm</button>}
      </section>
      {selectedId && <SupportConversationDetail key={selectedId} id={selectedId} revision={revision}
        onClose={() => setSelectedId(null)} onRefresh={refresh} />}
    </>}
  </>;
}
