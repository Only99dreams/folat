import { useState, useEffect, useCallback, useRef } from "react";
import { Outlet, useNavigate } from "react-router-dom";
import { Bell, Mail, Menu, Search, LogOut } from "lucide-react";
import { Link } from "react-router-dom";
import Sidebar from "./Sidebar";
import { useAuth } from "../auth/useAuth";
import {
  fetchNotifications,
  fetchUnreadNotificationCount,
  fetchUnreadMessagesCount,
  markNotificationRead,
  markAllNotificationsRead,
} from "../lib/db";
import { supabase } from "../lib/supabase";

type NotificationItem = {
  id: string;
  title: string;
  body: string;
  type: "info" | "warning" | "success" | "error";
  is_read: boolean;
  created_at: string;
  link?: string;
};

export default function DashboardLayout() {
  const [sidebarOpen, setSidebarOpen] = useState(false);
  const closeSidebar = useCallback(() => setSidebarOpen(false), []);
  const { user, logout } = useAuth();
  const navigate = useNavigate();

  // Notification state
  const [notifOpen, setNotifOpen] = useState(false);
  const [notifications, setNotifications] = useState<NotificationItem[]>([]);
  const [unreadCount, setUnreadCount] = useState(0);
  const [unreadMessagesCount, setUnreadMessagesCount] = useState(0);
  const [mobileSearchOpen, setMobileSearchOpen] = useState(false);
  const notifBtnRef = useRef<HTMLDivElement>(null);
  const notifDropdownRef = useRef<HTMLDivElement>(null);
  const refreshTimer = useRef<ReturnType<typeof setTimeout> | null>(null);

  const loadNotifications = useCallback(async () => {
    if (!user?.id) return;
    try {
      const [notifs, count, unreadMessages] = await Promise.all([
        fetchNotifications(user.id),
        fetchUnreadNotificationCount(user.id),
        fetchUnreadMessagesCount(user.id),
      ]);
      setNotifications(notifs);
      setUnreadCount(count);
      setUnreadMessagesCount(unreadMessages);
    } catch (error) {
      console.error("Failed to load top-bar notifications:", error);
    }
  }, [user]);

  // Coalesce bursts of realtime events into a single refresh.
  const scheduleNotificationsRefresh = useCallback(() => {
    if (refreshTimer.current) clearTimeout(refreshTimer.current);
    refreshTimer.current = setTimeout(() => loadNotifications(), 500);
  }, [loadNotifications]);

  // Polling is only a fallback for dropped realtime events. Keep it slow and
  // skip it entirely while the tab is hidden to avoid constant DB reads.
  useEffect(() => {
    const initialLoad = setTimeout(loadNotifications, 0);
    const interval = setInterval(() => {
      if (document.visibilityState === "visible") loadNotifications();
    }, 300000);
    const onVisible = () => {
      if (document.visibilityState === "visible") scheduleNotificationsRefresh();
    };
    document.addEventListener("visibilitychange", onVisible);
    return () => {
      clearTimeout(initialLoad);
      clearInterval(interval);
      document.removeEventListener("visibilitychange", onVisible);
      if (refreshTimer.current) clearTimeout(refreshTimer.current);
    };
  }, [loadNotifications, scheduleNotificationsRefresh]);

  useEffect(() => {
    if (!user?.id) return;

    const notificationsChannel = supabase
      .channel(`notifications-${user.id}`)
      .on(
        "postgres_changes",
        {
          event: "*",
          schema: "public",
          table: "notifications",
          filter: `user_id=eq.${user.id}`,
        },
        () => {
          scheduleNotificationsRefresh();
        }
      )
      .subscribe();

    const messagesChannel = supabase
      .channel(`messages-inbox-${user.id}`)
      .on(
        "postgres_changes",
        {
          event: "*",
          schema: "public",
          table: "messages",
          filter: `recipient_id=eq.${user.id}`,
        },
        () => {
          scheduleNotificationsRefresh();
        }
      )
      .subscribe();

    return () => {
      supabase.removeChannel(notificationsChannel);
      supabase.removeChannel(messagesChannel);
    };
  }, [scheduleNotificationsRefresh, user]);

  // Close dropdown on outside click (checks both button and dropdown)
  useEffect(() => {
    function handleClick(e: MouseEvent) {
      const target = e.target as Node;
      const insideBtn = notifBtnRef.current && notifBtnRef.current.contains(target);
      const insideDropdown = notifDropdownRef.current && notifDropdownRef.current.contains(target);
      if (!insideBtn && !insideDropdown) {
        setNotifOpen(false);
      }
    }
    function handleKey(e: KeyboardEvent) {
      if (e.key === "Escape") setNotifOpen(false);
    }
    document.addEventListener("mousedown", handleClick);
    document.addEventListener("keydown", handleKey);
    return () => {
      document.removeEventListener("mousedown", handleClick);
      document.removeEventListener("keydown", handleKey);
    };
  }, []);

  const handleMarkRead = async (id: string) => {
    await markNotificationRead(id);
    loadNotifications();
  };

  const handleMarkAllRead = async () => {
    if (!user?.id) return;
    await markAllNotificationsRead(user.id);
    loadNotifications();
  };

  const handleLogout = () => {
    logout();
    navigate("/");
  };

  // Unassigned users get a clean full-page layout (no sidebar/header)
  if (user?.role === "unassigned") {
    return <Outlet />;
  }

  return (
    <div className="min-h-screen bg-gray-50">
      <Sidebar open={sidebarOpen} onClose={closeSidebar} />

      {/* Main area */}
      <div className="lg:ml-56 flex flex-col min-h-screen">
        {/* Top bar */}
        <header className="sticky top-0 z-20 bg-white border-b border-gray-100">
          <div className="flex items-center justify-between px-4 sm:px-6 py-3">
            {/* Hamburger + Search */}
            <div className="flex items-center gap-3 flex-1 min-w-0">
              <button
                onClick={() => setSidebarOpen(true)}
                className="lg:hidden p-2 rounded-lg hover:bg-gray-100 transition-colors"
                type="button"
                aria-label="Open menu"
              >
                <Menu className="w-5 h-5 text-navy-900" />
              </button>
              <div className="relative w-full max-w-md hidden sm:block">
                <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 w-4 h-4 text-gray-400" />
                <input
                  type="text"
                  placeholder="Search members, loans, staff..."
                  className="w-full pl-10 pr-4 py-2.5 text-sm border border-gray-200 rounded-xl placeholder:text-gray-300 focus:outline-none focus:ring-2 focus:ring-green-500 focus:border-transparent"
                  onKeyDown={(e: any) => {
                    if (e.key === "Enter") {
                      const q = e.currentTarget.value?.trim();
                      if (q) navigate(`/search?q=${encodeURIComponent(q)}`);
                    }
                  }}
                />
              </div>
            </div>

            {/* Right side */}
            <div className="flex items-center gap-2 sm:gap-4 ml-2">
              {/* Mobile search toggle */}
              <button
                onClick={() => setMobileSearchOpen(true)}
                className="sm:hidden p-2 text-gray-400 hover:text-navy-900 transition-colors"
                type="button"
                aria-label="Open search"
              >
                <Search className="w-5 h-5" />
              </button>
              <div ref={notifBtnRef} className="relative">
                <button
                  onClick={() => { setNotifOpen(!notifOpen); if (!notifOpen) loadNotifications(); }}
                  className="relative p-2 text-gray-400 hover:text-navy-900 transition-colors"
                  aria-haspopup="dialog"
                  aria-expanded={notifOpen}
                >
                  <Bell className="w-5 h-5" />
                  {unreadCount > 0 && (
                    <span className="absolute top-1 right-1 min-w-[18px] h-[18px] flex items-center justify-center px-1 text-[10px] font-bold text-white bg-red-500 rounded-full">
                      {unreadCount > 99 ? "99+" : unreadCount}
                    </span>
                  )}
                </button>

                {/* Notification dropdown */}
                {notifOpen && (
                  <div
                    ref={notifDropdownRef}
                    className="fixed left-2 right-2 top-14 sm:absolute sm:top-full sm:right-0 sm:left-auto mt-2 w-auto sm:w-96 bg-white rounded-xl shadow-xl border border-gray-100 z-50 max-h-[70vh] overflow-hidden"
                  >
                    <div className="flex items-center justify-between px-4 py-3 border-b border-gray-100">
                      <h3 className="text-sm font-bold text-navy-900">Notifications</h3>
                      {unreadCount > 0 && (
                        <button
                          onClick={handleMarkAllRead}
                          className="text-[11px] font-medium text-green-600 hover:underline"
                        >
                          Mark all as read
                        </button>
                      )}
                    </div>
                    <div className="max-h-80 overflow-y-auto divide-y divide-gray-50">
                      {notifications.length === 0 ? (
                        <div className="px-4 py-8 text-center">
                          <Bell className="w-8 h-8 text-gray-200 mx-auto mb-2" />
                          <p className="text-sm text-gray-400">No notifications yet.</p>
                        </div>
                      ) : notifications.slice(0, 20).map((n) => (
                        <div
                          key={n.id}
                          className={`px-4 py-3 hover:bg-gray-50 cursor-pointer transition-colors ${!n.is_read ? "bg-blue-50/40" : ""}`}
                          onClick={() => {
                            if (!n.is_read) handleMarkRead(n.id);
                            if (n.link) { navigate(n.link); setNotifOpen(false); }
                          }}
                        >
                          <div className="flex items-start gap-3">
                            <div className={`mt-0.5 w-2 h-2 rounded-full shrink-0 ${
                              n.type === "success" ? "bg-green-500" :
                              n.type === "warning" ? "bg-amber-500" :
                              n.type === "error" ? "bg-red-500" :
                              "bg-blue-500"
                            }`} />
                            <div className="min-w-0 flex-1">
                              <p className={`text-sm ${!n.is_read ? "font-semibold text-navy-900" : "text-gray-700"}`}>
                                {n.title}
                              </p>
                              <p className="text-xs text-gray-400 mt-0.5 line-clamp-2">{n.body}</p>
                              <p className="text-[10px] text-gray-300 mt-1">
                                {new Date(n.created_at).toLocaleDateString("en-US", { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" })}
                              </p>
                            </div>
                          </div>
                        </div>
                      ))}
                    </div>
                    {notifications.length > 0 && (
                      <div className="border-t border-gray-100 px-4 py-2.5 text-center">
                        <Link
                          to="/settings/notifications"
                          onClick={() => setNotifOpen(false)}
                          className="text-xs font-medium text-navy-900 hover:underline"
                        >
                          Notification Settings
                        </Link>
                      </div>
                    )}
                  </div>
                )}
              </div>
              <Link to="/communication/messages" className="relative p-2 text-gray-400 hover:text-navy-900 transition-colors hidden sm:block">
                <Mail className="w-5 h-5" />
                {unreadMessagesCount > 0 && (
                  <span className="absolute top-1 right-1 min-w-[18px] h-[18px] flex items-center justify-center px-1 text-[10px] font-bold text-white bg-green-600 rounded-full">
                    {unreadMessagesCount > 99 ? "99+" : unreadMessagesCount}
                  </span>
                )}
              </Link>
              <div className="flex items-center gap-3 pl-2 sm:pl-4 border-l border-gray-200">
                <Link to="/profile" className="text-right hidden sm:block hover:opacity-80 transition-opacity">
                  <p className="text-sm font-semibold text-navy-900">{user?.name ?? "User"}</p>
                  <p className="text-[10px] text-gray-400 uppercase tracking-wide">
                    ID: {user?.id ? user.id.slice(0, 8).toUpperCase() : "—"}
                  </p>
                  <p className="text-[10px] text-gray-400 uppercase tracking-wide">
                    {user?.roleLabel ?? "—"}
                  </p>
                </Link>
                <Link to="/profile" className="w-9 h-9 rounded-full bg-navy-900 flex items-center justify-center text-white text-sm font-bold shrink-0 hover:ring-2 hover:ring-green-500 transition-all overflow-hidden">
                  {user?.avatarUrl ? (
                    <img src={user.avatarUrl} alt="" className="w-full h-full object-cover" />
                  ) : (
                    user?.avatar?.[0] ?? "U"
                  )}
                </Link>
                <button
                  onClick={handleLogout}
                  title="Log out"
                  className="p-2 text-gray-400 hover:text-red-600 transition-colors"
                >
                  <LogOut className="w-4 h-4" />
                </button>
              </div>
            </div>
          </div>
        </header>

        {/* Mobile search overlay */}
        {mobileSearchOpen && (
          <div
            className="fixed inset-0 z-40 sm:hidden flex items-start p-4"
            onClick={() => setMobileSearchOpen(false)}
          >
            <div className="w-full max-w-md bg-white rounded-xl p-3 mx-auto" onClick={(e) => e.stopPropagation()}>
              <div className="relative">
                <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 w-4 h-4 text-gray-400" />
                <input
                  autoFocus
                  type="text"
                  placeholder="Search members, loans, staff..."
                  className="w-full pl-10 pr-4 py-2.5 text-sm border border-gray-200 rounded-xl placeholder:text-gray-300 focus:outline-none focus:ring-2 focus:ring-green-500 focus:border-transparent"
                  onKeyDown={(e: any) => {
                    if (e.key === "Enter") {
                      const q = e.currentTarget.value?.trim();
                      if (q) {
                        setMobileSearchOpen(false);
                        navigate(`/search?q=${encodeURIComponent(q)}`);
                      }
                    }
                  }}
                />
              </div>
            </div>
          </div>
        )}

        {/* Page content */}
        <main className="flex-1 p-4 sm:p-6">
          <Outlet />
        </main>

        {/* Status bar */}
        <footer className="bg-navy-900 text-gray-400 text-[10px] tracking-wide px-4 sm:px-6 py-2 flex items-center gap-4 sm:gap-6 overflow-x-auto">
          <span className="flex items-center gap-1.5 whitespace-nowrap">
            <span className="w-1.5 h-1.5 rounded-full bg-green-500" />
            Main Database: Optimal
          </span>
          <span className="items-center gap-1.5 whitespace-nowrap hidden sm:flex">
            <span className="w-1.5 h-1.5 rounded-full bg-green-500" />
            API Service: 14ms Latency
          </span>
          <span className="items-center gap-1.5 whitespace-nowrap hidden md:flex">
            <span className="w-1.5 h-1.5 rounded-full bg-green-500" />
            SMS Gateway: Active
          </span>
          <span className="ml-auto text-gray-500 whitespace-nowrap hidden sm:block">
            © 2025 FOLAT Cooperative Management System v2.1
          </span>
        </footer>
      </div>
    </div>
  );
}
