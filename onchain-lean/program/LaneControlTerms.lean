import LaneControlPublished

namespace Program.LaneControlTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic (data name)
open GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open MakerInitRule (part)
open LaneControlWire (payload)
variable {s t u v : SvmState} {r l b q : Ptr} {reg lane book : Raw} {msg : Bytes}

def epoch (b q : Ptr) : SolanaM Unit := do
  let x ← loadU64 q 8
  SolanaM.require (x != 0xffffffffffffffff) 6010
  SolanaM.require ((← loadU64 (dataPtr b) 182) == x+1) 6014

def matchesEpoch (book : Raw) (msg : Bytes) :=
  read msg 8 8+1 < 2^64 ∧ read book.data 182 8 = read msg 8 8+1

def Matches (book : Raw) (msg : Bytes) :=
  part book.data 190 429 = part msg 24 429 ∧ matchesEpoch book msg ∧
    part book.data 142 40 = part msg 453 40

theorem check (hb : BytesAt s (dataPtr b) book.data) (hq : BytesAt s q msg)
    (size : 619 ≤ book.data.length) (wide : 493 ≤ msg.length) (u : SvmState) :
    epoch b q s = .ok () u ↔ matchesEpoch book msg ∧ u = s := by
  have old : (s.readU64 (q+8)).toNat = read msg 8 8 := read64 hq 8 (by omega)
  have cur : (s.readU64 (dataPtr b+182)).toNat = read book.data 182 8 := read64 hb 182 (by omega)
  have good : s.readU64 (q+8) ≠ 0xffffffffffffffff ↔ read msg 8 8+1 < 2^64 := by
    rw [←old,Ne,←UInt64.toNat_inj,show (0xffffffffffffffff:Ptr).toNat = 2^64-1 by rfl]
    have := (s.readU64 (q+8)).toNat_lt
    omega
  simp only [epoch,matchesEpoch,bind_ok_iff,OwnerContext.one,loadU64,rawLoadU64,
    require_ok_iff,SvmStep.ok.injEq,bne_iff_ne,beq_iff_eq]
  by_cases fit : read msg 8 8+1 < 2^64
  · have add : (s.readU64 (q+8)+1).toNat = read msg 8 8+1 := by
      rw [←old]
      exact u64_add_ofNat_toNat_noWrap (k:=1) (by omega)
    have same : s.readU64 (dataPtr b+182) = s.readU64 (q+8)+1 ↔ read book.data 182 8 = read msg 8 8+1 := by
      rw [←UInt64.toNat_inj,add,cur]
    grind
  · grind

theorem spec (hb : BytesAt s (dataPtr b) book.data) (hq : BytesAt s q msg)
    (size : 619 ≤ book.data.length) (wide : 493 ≤ msg.length)
    (hi : s.stackSp.toNat ≤ (dataPtr b).toNat) (after : s.stackSp.toNat ≤ q.toNat)
    (space : 16 ≤ s.stackSp.toNat) (align : s.stackSp.toNat % 4 = 0) :
    Spec s (LaneControl.terms b q s) 16 (Matches book msg) := by
  have shape : BytesAt s (dataPtr b+190) (part book.data 190 429) := FundChunk.part hb 190 429 (by omega)
  have signed : BytesAt s (q+24) (part msg 24 429) := FundChunk.part hq 24 429 (by omega)
  have eq := LaneControlEqual.spec (n:=429) shape signed
    (by change _ = 429;simp [part];omega) (by change _ = 429;simp [part];omega) (by omega) align
  have split : LaneControl.terms b q = (do
    LaneControl.equal (dataPtr b+190) (q+24) 429
    epoch b q
    LaneControl.equal (dataPtr b+142) (q+453) 40 : SolanaM Unit) := by
    simp only [epoch,GovernRole.assoc]
    rfl
  rw [split]
  apply combine eq (b:=8)
  intro t _ fr
  have im := OwnerScratch.keepInput hb hi (below fr)
  have src := OwnerScratch.keepInput hq after (below fr)
  apply before (check im src size wide)
  have result : BytesAt t (dataPtr b+142) (part book.data 142 40) := FundChunk.part im 142 40 (by omega)
  have request : BytesAt t (q+453) (part msg 453 40) := FundChunk.part src 453 40 (by omega)
  have lev := fr.level
  exact LaneControlEqual.spec (n:=40) result request
    (by change _ = 40;simp [part];omega) (by change _ = 40;simp [part];omega) (by omega) (by omega)

theorem readback (hr : MakerHeader.Image s r reg) (hl : MakerHeader.Image s l lane)
    (im : LaneStartPublished.Image s b book) (hq : BytesAt s q msg)
    (rs : reg.data.length = 215) (ls : lane.data.length = 191)
    (size : 619 ≤ book.data.length) (wide : 493 ≤ msg.length)
    (after : s.stackSp.toNat ≤ q.toNat)
    (space : 16 ≤ s.stackSp.toNat) (align : s.stackSp.toNat % 4 = 0) :
    Spec s ((LaneControl.publication r l b >>= fun _ => LaneControl.terms b q) s) 16
      (LaneControlBook.verified reg lane book msg) := by
  apply GovernCheck.change (before (LaneControlPublished.publication hr hl im rs ls size)
    (spec im.header.bytes hq size wide im.header.above after space align))
  simp only [LaneControlBook.verified,Matches,matchesEpoch,and_assoc]

end Program.LaneControlTerms
