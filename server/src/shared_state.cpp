#include "shared_state.hpp"
#include "session.hpp"
#include <mutex>

bool
shared_state::join
(std::string const& usr, std::string const& pubkey, std::shared_ptr<session> s)
{
  {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = sessions_.find(usr);
    // Reject if a live session already holds this username
    if (it != sessions_.end() && it->second.lock()) // .lock - check still alive object or no, if no - return weak_ptr
      return false;

    sessions_[usr] = s;
    pubkeys_[usr] = pubkey;
  }
  broadcast_users();
  return true;
}
void
shared_state::leave
(const std::string &usr, const session *who)
{
  bool removed = false;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = sessions_.find(usr);
    if (it != sessions_.end() && (it->second.expired() || it->second.lock().get() == who))
    {
      sessions_.erase(it);
      pubkeys_.erase(usr);
      removed = true;
    }
  }
  
  if (removed)
    broadcast_users();
}

bool 
shared_state::send_to
(std::string const &to, const std::shared_ptr<const std::string> &msg)
{
  std::shared_ptr<session> target;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = sessions_.find(to);
    if (it != sessions_.end())
      target = it -> second.lock();
  }
  if (!target) 
    return false;
  else 
  {
    target -> send(msg);
    return true; 
  }
} 


void
shared_state::broadcast 
(std::shared_ptr<std::string const> const& msg)
{ 
  std::vector<std::shared_ptr<session>> targets;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    for (auto& el : sessions_) 
      if(auto s = el.second.lock()) targets.push_back(std::move(s));
  }
  for(auto & el : targets) el -> send(msg);
}

void
shared_state::broadcast_users()
{
  std::vector<std::pair<std::string, std::string>> users;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    users.reserve(sessions_.size());

    for (auto const& el : sessions_)
    {
      // Skip already destroyed sessions
      if (el.second.expired())
        continue;

      std::string pubkey;
      auto pk_it = pubkeys_.find(el.first);
      if (pk_it != pubkeys_.end())
        pubkey = pk_it->second;

      users.emplace_back(el.first, std::move(pubkey));
    }
  }

  // Build and serialize JSON outside the mutex
  json::array list;
  list.reserve(users.size());
  for (auto const& u : users)
  {
    json::object entry;
    entry["user"] = u.first;
    entry["pubkey"] = u.second;
    list.push_back(std::move(entry));
  }

  json::object obj;
  obj["type"] = "users";
  obj["list"] = std::move(list);

  auto msg = std::make_shared<std::string const>(json::serialize(obj));
  broadcast(msg);
}
