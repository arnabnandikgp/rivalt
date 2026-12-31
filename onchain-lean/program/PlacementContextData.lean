import PlacementContextView

namespace Program.PlacementContextData
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlacementBankTail (Tail)
open PlacementBankWitness (index)
variable {ip : Raw} {i clock : Ptr}
open PlacementChosen (cursor Chosen)
open PlacementPositionRule (address Named)
open PlacementPackedEntry (next)
variable {w z : SvmState} {gen : Ptr}

open AccountImage (KeyAt)
open PlacementContext (state base Pointers)
open MakerClock (ptr stamp)
open PlacementContextView (Known)
open PlacementPackedCheck (Allowed)
open PlacementBufferFrame (depth)
open CollectMask (Tracked)

def spent (msg : Bytes) := depth msg+112+80

theorem bounds (msg : Bytes) : 232 ≤ spent msg ∧ spent msg ≤ 288 := by
  unfold spent depth
  split <;> decide

theorem preserve {dest : Ptr} {n : Nat} (fr : Frame z u n)
    (low : z.stackSp.toNat ≤ dest.toNat) (hi : dest.toNat+33 ≤ 2^64)
    (key : KeyAt z dest k) (bump : z.readU8 (dest+32) = b) :
    KeyAt u dest k ∧ u.readU8 (dest+32) = b := by
  constructor
  · apply AccountImage.keyFrame key
    intro j bound
    apply fr.keep
    have size : (UInt64.ofNat j).toNat = j := by
      change j % 2^64 = j
      exact Nat.mod_eq_of_lt (by omega)
    rw [u64_add_toNat_noWrap (by omega)];omega
  · have pos : (dest+32).toNat = dest.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
    exact (fr.keep _ (by omega : z.stackSp.toNat ≤ (dest+32).toNat)).trans bump

structure Inputs (s t z a : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (mask i : Ptr) (k : Key) (b : UInt8) : Prop where
  frame : Frame s a (792+spent (BankWire.message s p xs len)+424)
  clock : ObserveTime.Values a (ptr t) e.clock
  address : KeyAt a (buffer (stamp t)) k
  bump : a.readU8 (buffer (stamp t)+32) = b
  level : (base z).toNat+424 = z.stackSp.toNat
  pointers : Pointers a (base z) (OwnerPair.program p xs len) (accPtr p xs 10)
    (count xs) (mask ||| (1 <<< i))
  marked : ∃ prior, Tracked mask (rest s p xs) prior ∧ Known (rest s p xs) prior ∧
    CollectView.View a (base z) (rest s p xs) (key (rows s p xs).exec 10 :: prior)

theorem inputs (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (room : 1504 ≤ s.stackSp.toNat) (rd : PlacementBankClock.Read s t e)
    (allow : Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask)
    (chosen : Chosen s p xs e i ip)
    (fr : Frame (stamp t) z (spent (BankWire.message s p xs len)))
    (addr : KeyAt z (buffer (stamp t)) k) (bump : z.readU8 (buffer (stamp t)+32) = b) :
    Inputs s t z (state z p len xs mask i) p len xs e mask i k b := by
  have first := rd.frame.level
  have next := fr.level
  have lim := (stamp t).stackSp.toNat_lt
  obtain ⟨short,long⟩ := bounds (BankWire.message s p xs len)
  have space : 424 ≤ z.stackSp.toNat := by omega
  have buf : (buffer (stamp t)).toNat+40 = (stamp t).stackSp.toNat :=
    (PlacementBranchStart.frame (by omega : 40 ≤ (stamp t).stackSp.toNat)).level
  have later : Frame z (state z p len xs mask i) 424 :=
    (PlacementContext.setup _ _ _ _ space).2
  obtain ⟨key,b⟩ := preserve later (by omega) (by omega) addr bump
  obtain ⟨all,level,pointers,marked⟩ :=
    PlacementContextView.view h ready tail (compose rd.frame fr) space chosen allow
  refine ⟨all,rd.value.preserved rd.fit ?_,key,b,level,pointers,marked⟩
  intro j lo _
  exact (compose fr later).keep j (by rw [rd.level];exact lo)

end Program.PlacementContextData
