import AdlPermitWire
import TickAdjust

namespace Program.AdlPermitSubtract
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open WideMemory TickCell
open WideDivide (pack)
open FundSigned (signed)
open TickMemberActive (Fields)
open Venue.Tick (Cell Member)
open TickDelta (Limits)
open CollectSequence (bind)
open AdlPermitExposure (removable subtract)
variable {s t u v : SvmState} {d p m w : Ptr} {x : Member} {c : Cell}

structure Room (d p m : Ptr) : Prop where
  page : d.toNat + 64 ≤ p.toNat
  pageEnd : p.toNat + 60 ≤ 2^64
  item : d.toNat + 64 ≤ m.toNat
  itemEnd : m.toNat + 83 ≤ 2^64

structure Kept (s t : SvmState) (d : Ptr) : Prop where
  keep : ∀ i : Ptr, d.toNat+64 ≤ i.toNat → t.mem i = s.mem i
  trace : traceOf t = traceOf s
  level : t.stackSp = s.stackSp

theorem Kept.thenDo (f : Kept s t d) (g : Kept t u d) : Kept s u d :=
  ⟨fun i h => (g.keep i h).trans (f.keep i h),g.trace.trans f.trace,g.level.trans f.level⟩

theorem Kept.read (f : Kept s t d) (a : Ptr) (lo : d.toNat+64 ≤ a.toNat)
    (hi : a.toNat+16 ≤ 2^64) : value t a = value s a :=
  unchanged hi (fun i _ _ => f.keep i (by omega))

theorem saved {r : Ptr} {n : Nat} (op : Stored s t r n)
    (lo : d.toNat ≤ r.toNat) (hi : r.toNat+16 ≤ d.toNat+64) : Kept s t d :=
  ⟨fun i _ => op.keep i (by unfold Outside inSpanNat;omega),op.quiet,op.level⟩

def writeHeader (d p : Ptr) (n : UInt32) : SolanaM Unit := do
  storeU32 d 0 n
  storeU64 d 4 (← loadU64 p 4)

theorem head (s : SvmState) (z : Room d p m) (n : UInt32) :
    ∃ t, writeHeader d p n s = .ok () t ∧ Kept s t d ∧
      t.readU32 d = n ∧ t.readU64 (d+4) = s.readU64 (p+4) := by
  obtain ⟨a,b,_,_⟩ := z
  have d4 : (d+4).toNat = d.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  have p4 : (p+4).toNat = p.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  let u := s.writeU32 d n
  have first : storeU32 d 0 n s = .ok () u := by simp only [storeU32,rawStoreU32,UInt64.add_zero,u]
  have gen : u.readU64 (p+4) = s.readU64 (p+4) :=
    MemBytes.readU64_writeU32_disj _ _ _ _ (by omega) (by omega) (by omega)
  refine ⟨u.writeU64 (d+4) (s.readU64 (p+4)),?_,⟨?_,rfl,rfl⟩,?_,SvmState.readU64_writeU64_same ..⟩
  · rw [writeHeader,bind first,bind (RouteRule.wordLoad ..),gen];rfl
  · intro i hi
    unfold u
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
        MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega)]
  · unfold u
    rw [MemBytes.readU32_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
        MemBytes.readU32_writeU32_self]

theorem keptHeader {a : Ptr} {n : Nat} (op : Stored s t a n)
    (lo : d.toNat+12 ≤ a.toNat) :
    t.readU32 d = s.readU32 d ∧ t.readU64 (d+4) = s.readU64 (d+4) := by
  have := a.toNat_lt
  have d4 : (d+4).toNat = d.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  exact ⟨MemBytes.readU32_of_mem_eq (by omega)
     (fun i _ _ => op.keep i (by unfold Outside inSpanNat;omega)),
    MemBytes.readU64_of_mem_eq (by omega)
     (fun i _ _ => op.keep i (by unfold Outside inSpanNat;omega))⟩

def calculate (d p m : Ptr) (n : UInt32) : SolanaM Unit := do
  writeHeader d p n
  Wide.sub (d+12) (p+12) (m+27)
  Wide.sub (d+28) (p+28) (m+43)
  let prior ← Wide.sign (p+28)
  SolanaM.require (prior == (← Wide.sign (m+43)) || prior == (← Wide.sign (d+28))) 6010
  Wide.sub (d+44) (p+44) (m+59)

theorem fitsWeight (a y : Int) (ha : -(2^127) ≤ a ∧ a < 2^127)
    (hy : y.natAbs ≤ 7*10^32) :
    (decide (2^127 ≤ pack a) == decide (2^127 ≤ pack y) ||
      decide (2^127 ≤ pack a) == decide (2^127 ≤ pack (a-y))) = true ↔
    -(2^127) ≤ a-y ∧ a-y < 2^127 := by
  rw [Bool.or_eq_true,beq_iff_eq,beq_iff_eq,Bool.eq_iff_iff (a:=decide _) (b:=decide _),
    Bool.eq_iff_iff (a:=decide _) (b:=decide _)]
  rw [decide_eq_true_eq,decide_eq_true_eq,decide_eq_true_eq]
  unfold pack
  omega

end Program.AdlPermitSubtract
