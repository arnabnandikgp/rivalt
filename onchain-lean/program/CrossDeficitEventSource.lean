import CrossDeficitCounters
import AdlPermitBytes
import DefaultPendingBinding

namespace Program.CrossDeficitEventSource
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

open CrossDeficitPlan (status advance seq changed)
open FundBuffer (Prefix Source)
open DefaultPendingBinding (extract)
variable {s t : SvmState} {q p : Ptr} {a : Raw}

theorem single {k n : Nat} {bs : Bytes} (h : Prefix k s t p bs n) (flag : UInt8)
    (space : 16+n+1 ≤ k := by decide) :
    ∃ u, storeU8 (p+16) (UInt64.ofNat n) flag t = .ok () u ∧
      Prefix k s u p (bs++[flag]) (n+1) := by
  have mem := EventBuffer.single h.frame _ flag h.atEnd (by rw [h.length];exact space)
  exact ⟨_,rfl,mem,by simp [h.length,Nat.add_assoc]⟩

def identity (b : Bundle) := address b.ma ++ field b.s.raw 74 8

theorem identityLength (len : 103 ≤ b.s.raw.data.length) :
    (identity b).length = 40 := by
  simp [identity,address,asBytes,field,width];omega

theorem identityPart (src : Source s q b.s.raw.data) (len : 103 ≤ b.s.raw.data.length)
    (link : linked b.s b.ma 42) : Source s (q+42) (identity b) := by
  have part := src.part 42 40 (by omega)
  have data : (b.s.raw.data.drop 42).take 40 = identity b := by
    rw [AdlPermitBytes.split _ 42 32 8]
    change field b.s.raw 42 32 ++ field b.s.raw 74 8 = _
    rw [AdlPermitBytes.encoding (by omega),link]
    rfl
  rw [data] at part
  exact part

structure Updated (s : SvmState) (p : Ptr) (a : Raw) : Prop where
  flag : Source s (p+213) [status a]
  policy : Source s (p+214) (encode 8 (advance a 214))
  epoch : Source s (p+222) (encode 8 (advance a 222))
  sequence : Source s (p+230) (encode 8 (seq a))

theorem updated (data : Source s p (changed a)) (len : a.data.length = 243) :
    Updated s p a := by
  have size : (changed a).length = 243 := by simp [changed,len,width]
  have img : (changed a).drop 0 = changed a := rfl
  conv at img => rhs; unfold changed; simp only [List.append_assoc]
  obtain ⟨_,tail⟩ := extract img (show (a.data.take 213).length = 213 by simp [len])
  obtain ⟨flag,tail⟩ := extract tail (show ([status a] : Bytes).length = 1 by rfl)
  obtain ⟨rev,tail⟩ := extract tail (width ..)
  obtain ⟨ep,tail⟩ := extract tail (width ..)
  obtain ⟨num,_⟩ := extract tail (width ..)
  have part (n i : Nat) (bs : Bytes) (h : ((changed a).drop i).take n = bs)
      (fit : i+n ≤ 243) (pos : 0 < n := by decide) : Source s (p+UInt64.ofNat i) bs := by
    rw [← h]
    exact data.part i n (by omega) pos
  exact ⟨part 1 213 _ flag (by decide),part 8 214 _ rev (by decide),
    part 8 222 _ ep (by decide),part 8 230 _ num (by decide)⟩

end Program.CrossDeficitEventSource
