import FlatDefaultWire
import CashSigner

namespace Program.FlatDefaultSeedsTable
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open LeanSVM.Verify.DslPdaExt
open CpiInvokeAuto
open GovernInput (Frame)
open AccountView (dataPtr)
open FlatDefaultRule (Bundle)
open FlatDefaultWire (Slots)
open EventBuffer
open Governance (field)

variable {s u : SvmState} {q : Slots} {b : Bundle}

abbrev base (s : SvmState) := s.stackSp-72
abbrev array (s : SvmState) := base s+8
abbrev group (s : SvmState) := array s+48
abbrev amount (b : Bundle) := UInt64.ofNat (FlatDefaultRule.draw b)

def initial (s : SvmState) :=
  {s with stackSp := base s}.writeU64 (base s+0) 0x687475615f736e69

def words (s : SvmState) (q : Slots) :=
  [base s,8,dataPtr q.m+42,4,dataPtr q.i+75,1,array s,3]

def stage (s : SvmState) (q : Slots) :=
  writeU64Table (array s) 0 (words s q) (initial s)

abbrev payout (q : Slots) (b : Bundle) :=
  FlatDefault.pay q.m q.i q.mint q.a q.v q.w q.tok (amount b)

theorem written (s : SvmState) (p a m i : Ptr) :
    CPI.writePdaSignerSeeds3 p a 8 m 4 i 1 s =
      .ok (p+48) (writeU64Table p 0 [a,8,m,4,i,1,p,3] s) := by
  simp only [CPI.writePdaSignerSeeds3,storeU64,rawStoreU64,Bind.bind,SolanaM.bind,Pure.pure,
    SolanaM.pure,writeU64Table,UInt64.add_assoc]
  rfl

theorem staged (s : SvmState) (q : Slots) (b : Bundle) :
    payout q b s = Cash.issue q.tok q.v q.mint q.w q.a (amount b) (group s) 1 (stage s q) := by
  have alloc : stackAlloc 72 s = .ok (base s) {s with stackSp := base s} := rfl
  have copy : storeU64 (base s) 0 0x687475615f736e69 {s with stackSp := base s} =
      .ok () (initial s) := rfl
  have table : CPI.writePdaSignerSeeds3 (base s+8) (base s) 8
      (dataPtr q.m+42) 4 (dataPtr q.i+75) 1 (initial s) = .ok (group s) (stage s q) :=
    written _ _ _ _ _
  rw [payout,FlatDefault.pay,CollectSequence.bind alloc,CollectSequence.bind copy,
    CollectSequence.bind table]

def tag : Bytes := [105,110,115,95,97,117,116,104]

theorem size (room : 72 < s.stackSp.toNat) :
    (base s).toNat + 72 = s.stackSp.toNat ∧ (array s).toNat = (base s).toNat + 8 := by
  have n : (base s).toNat + 72 = s.stackSp.toNat := by
    rw [base,u64_sub_toNat_noWrap (by change 72 ≤ _;omega),show (72:Ptr).toNat = 72 by rfl]
    omega
  have := s.stackSp.toNat_lt
  exact ⟨n,u64_add_ofNat_toNat_noWrap (k:=8) (by omega)⟩

theorem header (room : 72 < s.stackSp.toNat) :
    Sized 72 s (initial s) (base s) tag := by
  have a := startAt 72 s (base s) (Nat.le_of_eq (size room).1)
  exact wide a (base s+0) 0x687475615f736e69 rfl (by decide)

theorem outside (room : 72 < s.stackSp.toNat) {j : Ptr}
    (apart : j.toNat < (array s).toNat ∨ s.stackSp.toNat ≤ j.toNat) :
    (stage s q).mem j = (initial s).mem j := by
  obtain ⟨len,pos⟩ := size room
  have := s.stackSp.toNat_lt
  exact writeU64Table_out (array s) 0 (words s q) (initial s) j
    (by change (array s).toNat + 8*8 ≤ _;omega)
    (by change _ ∨ (array s).toNat + 8*8 ≤ _;omega)

theorem frame (room : 72 < s.stackSp.toNat) (q : Slots) :
    Frame s (stage s q) 72 := by
  refine ⟨(size room).1,?_,rfl⟩
  intro j hi
  rw [outside room (.inr hi)]
  exact (header room).keeps j hi

def seeds (b : Bundle) := tag ++ (field b.m.raw 42 4 ++ [byte b.i.raw 75])

def Signer (u : SvmState) (g : Ptr) (b : Bundle) :=
  ∃ p : Ptr, g ≠ 0 ∧ p ≠ 0 ∧ u.readU64 g = p ∧ u.readU64 (g+8) = 3 ∧
    decodeSignerSeedGroup u.mem p 3 = some (seeds b)

theorem table (room : 72 < s.stackSp.toNat)
    (market : FundBuffer.Source s (dataPtr q.m) b.m.raw.data)
    (ins : FundBuffer.Source s (dataPtr q.i) b.i.raw.data)
    (m : 83 ≤ b.m.raw.data.length) (i : 92 ≤ b.i.raw.data.length)
    (keep : ∀ j : Ptr, (base s).toNat ≤ j.toNat → u.mem j = (stage s q).mem j) :
    Signer u (group s) b := by
  obtain ⟨len,pos⟩ := size room
  have lim := s.stackSp.toNat_lt
  have g : (group s).toNat = (array s).toNat+48 :=
    u64_add_ofNat_toNat_noWrap (k:=48) (by omega)
  have mlen := market.image.fits
  have ilen := ins.image.fits
  have mp : (dataPtr q.m+42).toNat = (dataPtr q.m).toNat + 42 :=
    u64_add_ofNat_toNat_noWrap (k:=42) (by omega)
  have ip : (dataPtr q.i+75).toNat = (dataPtr q.i).toNat + 75 :=
    u64_add_ofNat_toNat_noWrap (k:=75) (by omega)
  have get (j : Nat) (lt : j < 8) :
      u.readU64 (array s + UInt64.ofNat (8*j)) = (words s q)[j]'lt := by
    have off : (array s + UInt64.ofNat (8*j)).toNat = (array s).toNat + 8*j :=
      u64_add_ofNat_toNat_noWrap (by omega)
    have same : u.readU64 (array s + UInt64.ofNat (8*j)) =
        (stage s q).readU64 (array s + UInt64.ofNat (8*j)) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun _ x _ => keep _ (by omega))
    rw [same]
    simpa only [Nat.zero_add,stage] using writeU64Table_get (array s) 0 (words s q) (initial s) j lt
      (by change (array s).toNat + 8*8 ≤ _;omega)
  have literal : memReadBytes u.mem (base s) 8 = tag := by
    apply CashCall.readSpan (bs:=tag)
    intro j lt
    have off : (base s+UInt64.ofNat j).toNat = (base s).toNat+j :=
      u64_add_ofNat_toNat_noWrap (by change j < 8 at lt;omega)
    rw [keep _ (by omega),outside room (.inl (by change j < 8 at lt;omega))]
    exact (header room).bytes j lt
  have alive := frame room q
  have after {p : Ptr} {xs : Bytes} (src : FundBuffer.Source s p xs) : BytesAt u p xs := by
    apply FundEvent.move src.image
    intro j lo _
    have hi := src.above
    exact (keep _ (by omega)).trans (alive.keep _ (by omega))
  have mid : memReadBytes u.mem (dataPtr q.m+42) 4 = field b.m.raw 42 4 := by
    have part : Output.Span u (dataPtr q.m+42) (field b.m.raw 42 4) :=
      Output.slice (after market) 42 4 (fun j _ => by rw [UInt64.ofNat_add,← UInt64.add_assoc];rfl)
    have length : (field b.m.raw 42 4).length = 4 := by simp [field];omega
    simpa only [length] using CashCall.readSpan part
  have bump : memReadBytes u.mem (dataPtr q.i+75) 1 = [byte b.i.raw 75] := by
    have eq : u.mem (dataPtr q.i+75) = byte b.i.raw 75 := AccountImage.asByte (after ins) 75 (by omega)
    simp only [memReadBytes,eq]
  refine ⟨array s,?_,?_,get 6 (by decide),?_,?_⟩
  · intro eq;rw [eq,UInt64.toNat_zero] at g;omega
  · intro eq;rw [eq,UInt64.toNat_zero] at pos;omega
  · rw [group,UInt64.add_assoc]
    exact get 7 (by decide)
  rw [seeds,←literal,←mid,←bump]
  change SeedGroupReady u (array s) 3 _
  refine SeedGroupReady.cons (part:=⟨base s,8⟩) ?_ (get 1 (by decide)) (by change (8:Ptr) ≤ _;decide) ?_ ?_
  · simpa [words] using get 0 (by decide)
  · intro _ eq;change base s = 0 at eq;rw [eq,UInt64.toNat_zero] at len;omega
  refine SeedGroupReady.cons (part:=⟨dataPtr q.m+42,4⟩) (get 2 (by decide)) ?_ (by change (4:Ptr) ≤ _;decide) ?_ ?_
  · rw [UInt64.add_assoc];exact get 3 (by decide)
  · intro _ eq;change dataPtr q.m+42 = 0 at eq;rw [eq,UInt64.toNat_zero] at mp;omega
  refine SeedGroupReady.cons (part:=⟨dataPtr q.i+75,1⟩) ?_ ?_ (by change (1:Ptr) ≤ _;decide) ?_ (SeedGroupReady.nil _ _)
  · rw [UInt64.add_assoc];exact get 4 (by decide)
  · rw [UInt64.add_assoc (array s) 16 16,UInt64.add_assoc (array s)];exact get 5 (by decide)
  · intro _ eq;change dataPtr q.i+75 = 0 at eq;rw [eq,UInt64.toNat_zero] at ip;omega

end Program.FlatDefaultSeedsTable
