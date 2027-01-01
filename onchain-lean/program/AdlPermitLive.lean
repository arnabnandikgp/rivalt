import AdlPermitScope

namespace Program.AdlPermitLive
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open CollectSequence (bind)
open GovernInput (Frame below)
open GovernCheck (Spec)
variable {slot : UInt64}

def ptr (s : SvmState) := s.stackSp-40
def start (s : SvmState) := {s with stackSp:=ptr s}
def stamp (s : SvmState) := ObserveTime.stamp (start s) (ptr s)

structure Clock (s : SvmState) (rt : Runtime) (slot : UInt64) : Prop where
  slotEq : s.slot = slot
  timeEq : s.unixTimestamp.toBitVec.toInt = rt.now
  aligned : s.stackSp.toNat % 8 = 0
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat

theorem readClock (h : Clock s rt slot) (room : 40 < s.stackSp.toNat) :
    getClock (ptr s) (start s) = .ok 0 (stamp s) ∧ Frame s (stamp s) 40 ∧
    ObserveTime.Values (stamp s) (ptr s) ⟨slot.toNat,rt.now⟩ := by
  have level : (ptr s).toNat+40 = s.stackSp.toNat := TickBacking.stack s 40 (by omega)
  have place : ObserveTime.Place (ptr s) := by
    have bound := h.below
    have fit := s.stackSp.toNat_lt
    have := h.aligned
    exact ⟨by intro z;rw [z] at level;change 0+40 = _ at level;omega,by omega,by omega,by omega⟩
  obtain ⟨call,result⟩ := ObserveTime.read (s:=start s) (c:=⟨slot.toNat,rt.now⟩)
    place (congrArg UInt64.toNat h.slotEq) h.timeEq
  have sp : (stamp s).stackSp = ptr s := result.sp
  have fr : Frame s (stamp s) 40 :=
    ⟨by rw [sp,level],fun j hi => result.keep _ (by omega),result.quiet⟩
  exact ⟨call,fr,result.data⟩

abbrev live (q : Slots) :=
  AdlPermit.live q.ix (dataPtr q.st) (dataPtr q.role) (dataPtr q.risk) (dataPtr q.e) (dataPtr q.ip)

abbrev Active (rt : Runtime) (slot : UInt64) (msg : Bytes) (b : Bundle) :=
  scope rt msg b ∧ TradeDecision.outcome b.st.raw b.risk.raw slot.toNat rt.now = none

theorem checked (h : Clock s rt slot) (room : 40 < s.stackSp.toNat)
    (im : Data s q b) (w : Width b) (ix : BytesAt s q.ix msg) (high : s.stackSp.toNat ≤ q.ix.toNat)
    (form : form msg) :
    Spec s (live q s) 40 (Active rt slot msg b) := by
  obtain ⟨call,frame,values⟩ := readClock h room
  have atSlot : (stamp s).readU64 (ptr s) = slot := UInt64.toNat_inj.mp values.slot
  have now : ((stamp s).readU64 (ptr s+32)).toBitVec.toInt = rt.now := values.now
  have data := im.later frame
  have run (t : SvmState) : live q s = .ok () t ↔ Active rt slot msg b ∧ t = stamp s := by
    rw [live,AdlPermit.live,bind (show stackAlloc 40 s = .ok (ptr s) (start s) by rfl),bind call,
      bind (show Owner.check (0 == (0:Ptr)) (stamp s) = .ok () (stamp s) by rfl),
      bind (RouteRule.wordLoad ..),bind_ok_iff,OwnerContext.one]
    simp only [AdlPermitScope.checked data w (OwnerScratch.keepInput ix high (below frame)) form now,
      and_assoc,exists_and_left,exists_eq_left]
    rw [bind (show loadU64 (ptr s) 0 (stamp s) = .ok slot (stamp s) by
      simp only [loadU64,rawLoadU64,UInt64.add_zero,atSlot]),
      AdlPermitPrefix.accepted data.st.bytes w.st data.risk.bytes w.risk,now]
  exact ⟨by simp [GovernProof.Success,run],fun t op => by rw [((run t).mp op).2];exact frame⟩

theorem consequence (h : Active rt slot msg b) (clock : Clock s rt slot) :
    (Venue.Release.leg b.ip.raw).q ≠ 0 ∧ ActivateBounds.Valid b.risk.raw := by
  have ok := h.2
  rw [← clock.timeEq] at ok
  have profile := TradeDecision.valid.mp ok
  have lot := h.1.2.2.2.2.2.2.2
  have lt : word b.ip.raw 57 ≠ 0 := lot
  rw [ne_eq,← UInt64.toNat_inj,word,UInt64.toNat_ofNat',UInt64.toNat_zero] at lt
  refine ⟨?_,profile.2.2.2.2.2.2.2.2.2⟩
  change RiskWire.signed b.ip.raw.data 57 8 ≠ 0
  simp only [RiskWire.signed]
  split <;> omega

end Program.AdlPermitLive
