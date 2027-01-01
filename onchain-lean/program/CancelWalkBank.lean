import CancelWalkCheck
import CancelEntryCross
import PlacementIndividualSetup

namespace Program.CancelWalkBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementIndividualSetup (base allocated alloc)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i m n : Nat} {corrected packed : Bool}

/-- The cross keeper reads the authenticated domain and margin.
Its witnesses begin immediately after the seven fixed slots. -/
def book (s u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) : Book :=
  let y := rows s p xs
  let c := CashDecoded.context ⟨y.actor,y.dom,y.ma,y.dom,y.dom,y.dom,y.dom,y.dom,y.dom⟩
  ⟨base (stamp u),dataPtr (accPtr p xs 4),e,c,y.ma,rest s p xs,dir,map⟩

structure Tail (xs : List SerializedAccSpec) (keys : Nat → Key) : Prop where
  canonical : BankAlias.Canonical xs keys
  original : Original xs
  passive : ∀ j, 7 ≤ j → j < xs.length → (descriptor xs j).isExecutable = 0

theorem receiver (h : CancelGateRaw.Runtime s p xs len e) (fr : Frame s w n) :
    Address.Stored (input w) (OwnerPair.program p xs len) e.runtime.clearing := by
  have low : 0x400000000 ≤ p.toNat := h.bank.wire.aboveAccLo
  have high := h.bank.wire.noWrap
  have endAt : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    h.bank.wire.accPtr_toNat (Nat.le_refl _)
  have msg : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have pid : (OwnerPair.program p xs len).toNat = (OwnerPair.message p xs).toNat+len.toNat :=
    u64_add_toNat_noWrap (by omega)
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  rw [← h.receiverId]
  apply CollectProgress.held (s:=s) (fun j ge => fr.keep j (by omega))
  exact BankWire.stored (s:=input s) (by change 0x400000000 ≤ _;omega) (by omega)

variable (h : CancelGateRaw.Runtime s p xs len e) (suffix : Tail xs keys)
include h suffix

theorem table (f : Frame s w n) (lo : 7 ≤ i) (hi : i+m ≤ xs.length) :
    CollectTable.Table w (accPtr p xs i) (BankWithdrawalTable.segment s p xs i m) := by
  induction m generalizing i with
  | zero => trivial
  | succ m ih =>
    have idx : i < xs.length := by omega
    have orig := suffix.original i lo idx
    rw [BankWithdrawalTable.segment,List.range'_succ,List.map_cons,CollectTable.Table,
      BankWithdrawalSlot.following h.bank idx orig f]
    exact ⟨CollectTable.moved (BankWithdrawalSlot.stable h.bank f)
      (BankWithdrawalSlot.image h.bank idx orig (suffix.passive i lo idx)),
      BankWithdrawalSlot.limit h.bank idx orig,ih (by omega) (by omega)⟩

variable (got : Reached s t u p len height tail xs e packed)
include got

omit h in
theorem witness : BankWithdrawalTable.Witness xs := by
  constructor
  · intro j hi
    by_cases low : j < 7
    · exact got.fixed.bank.input.original j low
    · exact suffix.original j (by omega) hi
  · intro j lo hi
    exact suffix.passive j (by omega) hi

theorem initial (space : 256 ≤ (stamp u).stackSp.toNat) (dir : RiskWire.Directory)
    (map : Nat → RiskWire.Keys) :
    PlacementCrossSetup.Inputs (allocated (stamp u)) (book s u p xs e dir map)
      (accPtr p xs 1) (OwnerPair.program p xs len) (accPtr p xs 7) (count xs) (ptr u) := by
  obtain ⟨stack,top⟩ := alloc space
  have rd := got.fixed.lookup.clock
  have all := compose rd.frame stack
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have dep := rd.frame.level
  have fixed := got.fixed.bank.input
  have many := fixed.many
  have im := CancelGateInput.images fixed
  have wit := witness suffix got
  have tab : BankTable.Table s p xs len := ⟨h.bank.wire,h.bank.low,wit.original⟩
  have atDom := BankTable.bound tab fixed.dom.index
  have ge : 0x400000000 ≤ (accPtr p xs 1).toNat := atDom.base
  have dom : Address.Stored (input (allocated (stamp u))) (keyPtr (accPtr p xs 1))
      (rows s p xs).dom.account.key := by
    refine ⟨?_,FundEvent.move (keyAfter im.dom.info.address all).bytes (fun _ _ _ => rfl)⟩
    change 0x400000000 ≤ _
    rw [atDom.key];omega
  have clock := rd.value.preserved rd.fit (t:=allocated (stamp u))
    (fun j lo _ => stack.keep j (by rw [rd.level];exact lo))
  have num : (count xs).toNat = (rest s p xs).length :=
    got.fixed.bank.remaining.trans CancelIsolatedIndex.length.symm
  have unique : ((rest s p xs).map (·.account.key)).Nodup :=
    BankWithdrawalTable.nodup wit suffix.canonical (by omega)
  refine ⟨receiver h all,dom,clock,(after im.ma all).bytes,im.maSize,
    (BankTable.slot tab fixed.ma.index).high,table h suffix all (by decide) (by omega),
    num,num ▸ got.fixed.bank.cap,unique,Nat.le_refl _,?_,?_,rd.fit⟩
  · change (base (stamp u)).toNat+256 ≤ 0x400000000;omega
  · change (base (stamp u)).toNat+256 ≤ (ptr u).toNat
    rw [top,rd.level];exact Nat.le_refl _

end Program.CancelWalkBank
