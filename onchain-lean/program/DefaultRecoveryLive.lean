import DefaultRecoveryHeader
import DefaultPendingLive
import DefaultPendingPolicy

namespace Program.DefaultRecoveryLive
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open AdlPermitLive (Clock ptr start stamp readClock)

theorem scope {now : Ptr} (im : Data s (ptrs q) (common b)) (w : Width (common b))
    (time : now.toBitVec.toInt = rt.now) :
    DefaultRecovery.scope (dataPtr q.role) (dataPtr q.e) (dataPtr q.ip) now s = .ok () t ↔
      authorized rt b ∧ t = s := by
  have := w.role
  have := w.ip
  have := w.e
  have endAt : (s.readU64 (dataPtr q.role+79)).toBitVec.toInt = RiskWire.signed b.role.raw.data 79 8 :=
    OwnerDelegate.signedRead (read64 im.role.bytes 79 (by omega))
  have gen : s.readU64 (dataPtr q.e+94) = word b.e.raw 94 := OwnerRead.wordAt im.e.bytes 94 (by omega)
  have pos : s.readU64 (dataPtr q.ip+129) = word b.ip.raw 129 := OwnerRead.wordAt im.ip.bytes 129 (by omega)
  have amount : FundSigned.signed (WideMemory.value s (dataPtr q.e+182)) = RiskWire.signed b.e.raw.data 182 16 :=
    FundSigned.decode im.e.bytes 182 (by omega)
  have good := AdlPermitScope.positive s (dataPtr q.e+182)
  rw [amount] at good
  rw [DefaultRecovery.scope,bind (RouteRule.wordLoad ..),bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,FundFresh.less,time,endAt,and_assoc,exists_and_left,exists_eq_left]
  rw [bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
    bind (WideOperation.zero ..),bind (WideOperation.sign ..)]
  simp only [require_ok_iff,Bool.and_eq_true,beq_iff_eq,pos,gen,and_assoc]
  rw [Bool.and_eq_true] at good
  grind

abbrev Active (rt : Runtime) (slot : UInt64) (b : Bundle) :=
  authorized rt b ∧ TradeDecision.outcome b.st.raw b.risk.raw slot.toNat rt.now = none

def live (q : Slots) :=
  DefaultRecovery.live (dataPtr q.st) (dataPtr q.role) (dataPtr q.risk)
    (dataPtr q.e) (dataPtr q.ip)

theorem checked (h : Clock s rt slot) (room : 40 < s.stackSp.toNat)
    (im : Data s (ptrs q) (common b)) (w : Width (common b)) :
    live q s = .ok () t ↔ Active rt slot b ∧ t = stamp s := by
  obtain ⟨call,frame,values⟩ := readClock h room
  have atSlot : (stamp s).readU64 (ptr s) = slot := UInt64.toNat_inj.mp values.slot
  have now : ((stamp s).readU64 (ptr s+32)).toBitVec.toInt = rt.now := values.now
  have data := im.later frame
  rw [live,DefaultRecovery.live,bind (show stackAlloc 40 s = .ok (ptr s) (start s) by rfl),
    bind call,bind (show Owner.check (0 == (0:Ptr)) (stamp s) = .ok () (stamp s) by rfl),
    bind (RouteRule.wordLoad ..),bind_ok_iff,OwnerContext.one]
  simp only [scope data w now,and_assoc,exists_and_left,exists_eq_left]
  rw [bind (show loadU64 (ptr s) 0 (stamp s) = .ok slot (stamp s) by
      simp only [loadU64,rawLoadU64,UInt64.add_zero,atSlot])]
  have test := AdlPermitPrefix.accepted (slot:=slot) (now:=(stamp s).readU64 (ptr s+32))
    (t:=t) data.st.bytes w.st data.risk.bytes w.risk
  simp only [ptrs,common] at test
  rw [test,now]

def limit (q : Slots) : SolanaM Unit := do
  SolanaM.require ((← loadU64 (dataPtr q.risk) 214) != 0xffffffffffffffff &&
    (← loadU64 (dataPtr q.risk) 230) != 0xffffffffffffffff) 6010

theorem advances (im : Data s (ptrs q) (common b)) (w : Width (common b)) :
    limit q s = .ok () t ↔ room b.risk.raw ∧ t = s := by
  have := w.risk
  have rev : s.readU64 (dataPtr q.risk+214) = word b.risk.raw 214 := OwnerRead.wordAt im.risk.bytes 214 (by omega)
  have seq : s.readU64 (dataPtr q.risk+230) = word b.risk.raw 230 := OwnerRead.wordAt im.risk.bytes 230 (by omega)
  rw [limit,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),rev,seq,require_ok_iff,
    Bool.and_eq_true,bne_iff_ne,bne_iff_ne,DefaultPendingPolicy.room,DefaultPendingPolicy.room]

end Program.DefaultRecoveryLive
