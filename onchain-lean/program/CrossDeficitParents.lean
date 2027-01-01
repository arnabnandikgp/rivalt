import CrossDeficitFields

namespace Program.CrossDeficitParents
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open BankSlot (Slot)
open CollectSequence (bind)
open AdlPermitHeader (view)
open CrossDeficitWire (Slots)
variable {s t u : SvmState} {p len : Ptr} {q : Slots}
open JournalOpenSpace (Parent)
open GovernInput (Frame)
open CrossDeficitHeader (Images)
open CrossDeficitSeeds CrossDeficitFields
open GovernLookup (domainResult)
open GovernCheck (Spec combine asSpec)

theorem sessionTest (im : Data s q b) (w : Width b) (t : SvmState) :
    sessionFields q s = .ok () t ↔ sessionRel b ∧ t = s := by
  have := w.sess
  have lk10 : AccountImage.KeyAt s (dataPtr q.session+10) (key b.s.raw 10) :=
    AccountImage.asKey im.sess.bytes 10 (by omega)
  have lk42 : AccountImage.KeyAt s (dataPtr q.session+42) (key b.s.raw 42) :=
    AccountImage.asKey im.sess.bytes 42 (by omega)
  have v8 : s.mem (dataPtr q.session+8) = byte b.s.raw 8 :=
    AccountImage.asByte im.sess.bytes 8 (by omega)
  have v98 : s.mem (dataPtr q.session+98) = byte b.s.raw 98 :=
    AccountImage.asByte im.sess.bytes 98 (by omega)
  have id : s.readU64 (dataPtr q.session+74) = word b.s.raw 74 :=
    OwnerRead.wordAt im.sess.bytes 74 (by omega)
  obtain ⟨valid,read⟩ := active im w
  unfold pointer at valid read
  rw [sessionFields]
  simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    AccountImage.keyEq lk10 im.d.key.bytes.data,AccountImage.keyEq lk42 im.ma.key.bytes.data,
    and_assoc,exists_and_left,exists_eq_left]
  rw [UInt64.add_zero] at read
  simp [linked,current,loadU8,rawLoadU8,loadU64,rawLoadU64,loadU32,rawLoadU32,
    valid,read,UInt64.add_zero,require_ok_iff,id,v8,v98,and_assoc]
  <;> grind

abbrev margin (q : Slots) := CrossDeficitAccounts.margin q.domain q.margin q.pid
abbrev session (q : Slots) := CrossDeficitAccounts.session q.domain q.margin q.session q.pid

theorem marginSpec (im : Data s q b) (w : Width b) (room : 104 ≤ s.stackSp.toNat) :
    Spec s (margin q s) 104 (marginLookup s q = some b.ma.raw.account.key ∧ marginRel b) := by
  have parts : margin q = (OrderStart.marginKey q.margin q.pid >>= fun _ => marginFields q) := rfl
  rw [parts]
  exact combine (marginAddress (q:=q) im.ma.key room) fun _ _ fr =>
    asSpec (marginTest (im.later fr) w)

theorem sessionSpec (im : Data s q b) (w : Width b) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (session q s) 112 (sessionLookup s q = some b.s.raw.account.key ∧ sessionRel b) := by
  have parts : session q = (CrossDeficitAccounts.sessionKey q.margin q.session q.pid >>=
    fun _ => sessionFields q) := rfl
  rw [parts]
  exact combine (sessionAddress (q:=q) im.sess.key room) fun _ _ fr =>
    asSpec (sessionTest (im.later fr) w)

structure Services (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  domain : domainResult s q.domain q.pid =
    rt.env.derive ([Creation.seed "domain",did b] ++ [[byte b.d.raw 9]])
  marginKey : ∀ t, ProducerEnroll.domain q.domain q.pid s = .ok () t →
    marginLookup t q = rt.env.derive (StartRule.marginSeeds b.ma.raw)
  sessionKey : ∀ t u, ProducerEnroll.domain q.domain q.pid s = .ok () t →
    margin q t = .ok () u →
    sessionLookup u q = rt.env.derive (sessionSeeds b ++ [[byte b.s.raw 9]])

def run (q : Slots) : SolanaM Unit := do
  ProducerEnroll.domain q.domain q.pid
  margin q
  session q

theorem accepted (im : Data s q b) (w : Width b)
    (svc : Services s q rt b) (room : 304 ≤ s.stackSp.toNat) :
    Spec s (run q s) 304 (parents rt b) := by
  have d := JournalOpenAddress.domainSpec (pid:=q.pid) im.d w.d (by omega)
  rw [svc.domain] at d
  have m (t : SvmState) (domain : ProducerEnroll.domain q.domain q.pid s = .ok () t)
      (fr : Frame s t 88) :
      Spec t ((margin q >>= fun _ => session q) t) 216
        ((rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧ marginRel b)
          ∧ (pda rt b.s (sessionSeeds b) ∧ sessionRel b)) := by
    have := fr.level
    have ma := marginSpec (im.later fr) w (by omega)
    rw [svc.marginKey t domain] at ma
    refine combine (b:=112) ma ?_
    intro u passed after
    have := after.level
    have ses := sessionSpec ((im.later fr).later after) w (by omega)
    rw [svc.sessionKey t u domain passed] at ses
    exact ses
  apply GovernCheck.change (combine d m)
  simp only [parents,pda,current,marginRel,sessionRel,and_assoc]

end Program.CrossDeficitParents
