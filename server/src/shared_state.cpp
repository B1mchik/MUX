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
    profiles_[usr] = json::object{};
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
      profiles_.erase(usr);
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
  struct user_snapshot
  {
    std::string user;
    std::string pubkey;
    json::object profile;
  };

  std::vector<user_snapshot> users;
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

      json::object profile;
      auto pr_it = profiles_.find(el.first);
      if (pr_it != profiles_.end())
        profile = pr_it->second;

      users.push_back({el.first, std::move(pubkey), std::move(profile)});
    }
  }

  // Build and serialize JSON outside the mutex
  json::array list;
  list.reserve(users.size());
  for (auto& u : users)
  {
    json::object entry;
    entry["user"] = std::move(u.user);
    entry["pubkey"] = std::move(u.pubkey);
    entry["profile"] = std::move(u.profile);
    list.push_back(std::move(entry));
  }

  json::object obj;
  obj["type"] = "users";
  obj["list"] = std::move(list);

  auto msg = std::make_shared<std::string const>(json::serialize(obj));
  broadcast(msg);
}


void
shared_state::update_profile
(std::string const& usr, json::object profile)
{
  bool ok = false;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = sessions_.find(usr);
    if (it != sessions_.end() && !it->second.expired())
    {
      profiles_[usr] = profile;
      ok = true;
    }
  }
  if (!ok)
    return;

  json::object obj;
  obj["type"] = "profile";
  obj["user"] = usr;
  obj["profile"] = std::move(profile);

  auto msg = std::make_shared<std::string const>(json::serialize(obj));
  broadcast(msg);
}
