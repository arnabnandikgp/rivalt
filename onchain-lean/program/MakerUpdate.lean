import MakerClock

namespace Program.MakerUpdate
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic

open MakerClock GovernInput

theorem lift {k : Nat} (frame : Frame s t k) (h : MakerCommit.Result t post p e q b a) :
    MakerCommit.Result s post p e q b a := by
  have := frame.level
  exact ⟨h.image,h.eventLog.trans (OwnerEmit.loggedTrace _ frame.trace),
    fun j hi ex => (h.frame j (by omega) ex).trans (frame.keep j hi)⟩

theorem decision (h : Input s actor book acc ix e who b a msg) :
    MakerDecision.error e who b a (terms msg) = none ↔
      MakerRule.authorized e who b = true ∧ current e (terms msg) b a = true :=
  MakerVerdict.decision (MakerClock.read h).2.2

theorem committed (h : Input s actor book acc ix e who b a msg)
    (good : MakerDecision.error e who b a (terms msg) = none) :
    ∃ post, MakerPublish.update actor book acc ix s = .ok () post ∧
      MakerCommit.Result s post (data acc) e (terms msg) b a := by
  obtain ⟨eq,fr,inputs⟩ := MakerClock.read h
  obtain ⟨post,op,done⟩ := MakerVerdict.committed inputs good
  exact ⟨post,eq.trans op,lift fr done⟩

theorem refused (h : Input s actor book acc ix e who b a msg)
    (bad : MakerDecision.error e who b a (terms msg) = some code) :
    MakerPublish.update actor book acc ix s = .err code (stamp s) ∧ Frame s (stamp s) 40 := by
  obtain ⟨eq,fr,inputs⟩ := MakerClock.read h
  exact ⟨eq.trans (MakerVerdict.refused inputs bad),fr⟩

end Program.MakerUpdate
