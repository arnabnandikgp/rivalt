import LaneEndProbe

namespace Program.LaneEndSeen
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
variable {m p l q r f pid a d n len prior atoms : Ptr} {id : Key}
    {xs : List SerializedAccSpec} {i j used : Nat} {k : Bool}
    {e : FirmRule.Env} {find : List Bytes → Option Key}
open LaneEndProbe (Failed readonly)
open LaneEndAliasSeek (Hit)
open LaneEndBankRows (ptr)
variable {v w : SvmState} {sz : Nat} {op : SolanaM Unit}

def Seen (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (size : Ptr) :=
  ∃ a id, Hit xs 5 s p a id ∧ s.readU64 (a+ABI.accDataLenOffset) = size

structure Search (s t : SvmState) (p len n pid : Ptr) (xs : List SerializedAccSpec) (used : Nat)
    (e : FirmRule.Env) : Prop where
  input : BankObserved.Input s p xs len
  frame : Frame s t used
  fixed : LaneEndUnique.Fixed xs
  size : 6+n.toNat = xs.length
  program : Address.Stored t pid e.clearing
  ms : (record s p xs 3).data.length = 1698

theorem address (r n : Ptr) : BankActiveProbe.ReadOnly (inputAddr r n) := by
  unfold inputAddr
  exact BankActiveProbe.bind (BankActiveProbe.check _ _) fun _ =>
    BankActiveProbe.bind (BankActiveProbe.check _ _) fun _ => by intro s;rfl

theorem seen (h : BankObserved.Input s p xs len)
    (lo : 5 < i) (hi : i < xs.length) (orig : (descriptor xs i).isDup = false)
    (size : (record s p xs i).data.length = n.toNat) : Seen s p xs n := by
  have im := (BankSlot.setup h.wire h.low (BankTable.member hi) orig).1
  exact ⟨accPtr p xs i,(record s p xs i).account.key,⟨i,lo,hi,orig,rfl,rfl⟩,
    OwnerAdmission.readLength im.info _ size⟩

variable (ctx : Search s t p len n pid xs used e)
include ctx

theorem later (fr : Frame t u sz) : Search s u p len n pid xs (used+sz) e :=
  ⟨ctx.input,compose ctx.frame fr,ctx.fixed,ctx.size,keyAfter ctx.program fr,ctx.ms⟩

theorem margin :
    BytesAt t (ptr p xs 3) (record s p xs 3).data ∧ t.stackSp.toNat ≤ (ptr p xs 3).toNat := by
  have size := ctx.size
  have im := (BankSlot.setup ctx.input.wire ctx.input.low
    (BankTable.member (i:=3) (by omega)) (ctx.fixed 3 (by decide))).1
  have low := Nat.le_trans ctx.input.low im.high
  have level := ctx.frame.level
  exact ⟨OwnerScratch.keepInput im.data low (below ctx.frame),
    Nat.le_trans (show t.stackSp.toNat ≤ s.stackSp.toNat by omega) low⟩

theorem owner (room : 128 ≤ t.stackSp.toNat) :
    Failed t (LaneEndLookup.run p xs n (ptr p xs 3) pid) ∨
      ∃ r u, LaneEndLookup.run p xs n (ptr p xs 3) pid t = .ok r u ∧
        Frame t u 128 ∧ Seen s p xs 100 := by
  cases lookup : LaneEndFind.answer (t.stackSp-128+88) (LaneEndFind.search t (ptr p xs 3) pid) with
  | none =>
    obtain ⟨c,u,err,tr⟩ := LaneEndFind.denied lookup
    exact .inl ⟨c,u,by rw [LaneEndLookup.run,LaneEndOwnerRow.parts,LaneEndCounter.fail err],tr⟩
  | some id =>
    obtain ⟨u,op,fr,key⟩ := LaneEndFind.accepted room lookup
    have next := later ctx fr
    rcases LaneEndAliasSeek.search ctx.input next.frame key (i:=5) (Nat.le_of_eq ctx.size) rfl 6002 with
      missing|⟨a,hit,j,lo,hi,orig,_,rfl⟩
    · exact .inl ⟨6002,u,by rw [LaneEndLookup.run,LaneEndOwnerRow.parts,MakerClock.bind op,
        LaneEndCounter.fail missing],fr.trace⟩
    rcases readonly (LaneEndReads.loadRow (ptr p xs 3) (accPtr p xs j) pid) u with ⟨c,no⟩|⟨r,yes⟩
    · exact .inl ⟨c,u,by rw [LaneEndLookup.run,LaneEndOwnerRow.parts,MakerClock.bind op,
        MakerClock.bind hit,no],fr.trace⟩
    have view := LaneEndWitnessHeader.account ctx.input next.frame hi orig
    have valid := ((LaneEndOwnerRow.loaded (e:=e) (margin next).1 ctx.ms view next.program).mp yes).1
    simp only [LaneEndOwnerRow.valid,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq] at valid
    refine .inr ⟨r,u,?_,fr,seen ctx.input lo hi orig (by change _ = 100;grind)⟩
    rw [LaneEndLookup.run,LaneEndOwnerRow.parts,MakerClock.bind op,MakerClock.bind hit,yes]

end Program.LaneEndSeen
