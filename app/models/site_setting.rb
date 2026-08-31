class SiteSetting < ApplicationRecord
  SINGLETON_ID = 1

  def self.current
    find_or_initialize_by(id: SINGLETON_ID)
  end

  def self.human_verification_required?
    where(id: SINGLETON_ID).pick(:human_verification_required) || false
  end
end
