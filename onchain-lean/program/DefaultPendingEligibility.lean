import DefaultPendingLive
import DefaultPendingPolicy

namespace Program.DefaultPendingEligibility
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width ptrs raw)
open DefaultPendingLive (live Active)
open AdlPermitLive (Clock stamp ptr)
open AdlPermitEligibility (delta start)
open AdlPermitWitnessed (Ready Exact)
open GovernInput (Frame below compose)
open CollectSequence (bind)
variable {slot : UInt64}

def verify (q : Slots) (n : Ptr) : SolanaM Unit := do
  let d ← stackAlloc 32
  let clk ← stackAlloc 40
  DefaultPendingWire.verify q n d clk
  DefaultPending.policy (dataPtr q.risk) q.ix

abbrev Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) (rest : List Row) :=
  live q (ptr (start s)) (AdlPermitLive.start (start s)) = .ok () (stamp (start s)) →
  DefaultPendingAudit.Service (stamp (start s)) (ptrs q) rt (raw b) rest

abbrev Valid (s : SvmState) (q : Slots) (rt : Runtime) (slot : UInt64) (msg : Bytes)
    (b : Bundle) (rest : List Row) :=
  byte b.risk.raw 242 = 0 ∧ Exact s q.first rest ∧
    eligible rt slot b.st.raw b.risk.raw b.ip.raw b.l.raw b.r.raw rest ∧ preview msg b.risk.raw

theorem parts (q : Slots) (n : Ptr) (s : SvmState) :
    verify q n s = (do
      live q (ptr (start s))
      DefaultPendingValue.finish (ptrs q) n (delta s)
      DefaultPending.policy (dataPtr q.risk) q.ix : SolanaM Unit) (AdlPermitLive.start (start s)) := by
  simp only [verify,DefaultPendingWire.verify,DefaultPending.eligibility,DefaultPendingValue.finish,
    DefaultPendingAudit.run,live,ptrs,GovernRole.assoc]
  rw [bind (show stackAlloc 32 s = .ok (delta s) (start s) by rfl),
    bind (show stackAlloc 40 (start s) = .ok (ptr (start s)) (AdlPermitLive.start (start s)) by rfl)]

structure Result (s t : SvmState) (slot : UInt64) (b : Bundle) : Prop where
  frame : ∃ n, 72 ≤ n ∧ n ≤ 560 ∧ Frame s t n
  debt : BytesAt t (delta s) (amount b)
  observed : BytesAt t (delta s-40) (encode 8 slot.toNat)

theorem checked (clock : Clock (start s) rt slot) (room : 560 ≤ s.stackSp.toNat)
    (im : Data s q b) (w : Width b) (ix : BytesAt s q.ix msg)
    (len : 16 ≤ msg.length) (high : s.stackSp.toNat ≤ q.ix.toNat)
    (acc : Ready s q.pid q.first rt rest) (small : rest.length < 2^64)
    (svc : Service s q rt b rest) :
    let step := verify q (UInt64.ofNat rest.length) s
    (GovernProof.Success step ↔ Valid s q rt slot msg b rest) ∧
    (∀ u, step = .ok () u → Result s u slot b) := by
  have level : (start s).stackSp.toNat+32 = s.stackSp.toNat := TickBacking.stack s 32 (by omega)
  have shift : Frame s (start s) 32 := ⟨level,fun _ _ => rfl,rfl⟩
  have fr := (AdlPermitLive.readClock clock (by omega)).2.1
  have head (t : SvmState) := DefaultPendingLive.checked (t:=t) clock (by omega) (im.later shift) w
  have restStep (active : Active rt slot b) :
      let finish := DefaultPendingValue.finish (ptrs q) (UInt64.ofNat rest.length)
        (delta s) (stamp (start s))
      (GovernProof.Success finish ↔ Exact s q.first rest ∧ DefaultPendingValue.Debt rt (raw b) rest) ∧
      (∀ u, finish = .ok () u → Result s u slot b ∧
        ∀ t, DefaultPending.policy (dataPtr q.risk) q.ix u = .ok () t ↔ preview msg b.risk.raw ∧ t = u) := by
    have base := DefaultPendingValue.checked clock (by omega) (im.later shift).common w.common
      (AdlPermitWitnessed.later acc shift) small (svc ((head _).mpr ⟨active,rfl⟩))
      (DefaultPendingLive.bounds active.2 clock) ⟨by rw [level];exact im.ip.above,
        by rw [level];exact im.risk.above⟩
    refine ⟨base.1,?_⟩
    intro u op
    obtain ⟨n,min,cap,t,f,e,bytes,now⟩ := base.2 u op
    have all := compose (compose shift fr) f
    have full : Frame s u (32+n) := by
      refine ⟨?_,fun j hi => (e.keep j (.inr (by omega))).trans (all.keep j hi),e.quiet.trans all.trace⟩
      rw [e.level]
      have := all.level
      omega
    exact ⟨⟨⟨32+n,by omega,by omega,full⟩,bytes,now⟩,
      fun _ => DefaultPendingPolicy.checked (im.later full) w (OwnerScratch.keepInput ix high (below full)) len⟩
  dsimp only
  rw [parts]
  have result (u : SvmState) (op : verify q (UInt64.ofNat rest.length) s = .ok () u) :
      Valid s q rt slot msg b rest ∧ Result s u slot b := by
    rw [parts] at op
    obtain ⟨⟨⟩,t,one,tail⟩ := (bind_ok_iff ..).mp op
    obtain ⟨active,rfl⟩ := (head _).mp one
    obtain ⟨⟨⟩,v,two,three⟩ := (bind_ok_iff ..).mp tail
    have proof := restStep active
    obtain ⟨fresh,⟨leg,cash⟩,aligned,page,neg⟩ := proof.1.mp ⟨_,two⟩
    obtain ⟨done,policy⟩ := proof.2 _ two
    obtain ⟨ok,rfl⟩ := (policy _).mp three
    exact ⟨⟨active.1,fresh,⟨active.2,leg,cash,aligned,page,neg⟩,ok⟩,done⟩
  refine ⟨⟨fun ⟨u,op⟩ => (result u ((parts ..).trans op)).1,?_⟩,
    fun u op => (result u ((parts ..).trans op)).2⟩
  rintro ⟨no,fresh,⟨valid,leg,cash,aligned,page,neg⟩,policy⟩
  have active : Active rt slot b := ⟨no,valid⟩
  have proof := restStep active
  obtain ⟨u,op⟩ := proof.1.mpr ⟨fresh,⟨leg,cash⟩,aligned,page,neg⟩
  refine ⟨u,?_⟩
  rw [bind ((head _).mpr ⟨active,rfl⟩),bind op]
  exact ((proof.2 _ op).2 _).mpr ⟨policy,rfl⟩

end Program.DefaultPendingEligibility
