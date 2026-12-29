import BankTriple
import OwnerCloseSpec

namespace Program.BankLinked
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

open BankTriple

def ChildService (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) (r : Runtime) :=
  ∀ t, OwnerThree.Checked s t p [a,b,d] len →
    r.derive (OwnerThree.seed (margin s p a b d) (target s p a b d)) (byte (target s p a b d) 9) =
      OwnerPosition.key t (acc p [a,b,d]) (OwnerThree.other p [a,b,d]) (OwnerPair.program p [a,b,d] len)

def MarginService (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) (r : Runtime) :=
  ∀ t, OwnerThree.Checked s t p [a,b,d] len →
    r.derive (parentSeed (owner s p a b d) (target s p a b d)) (byte (target s p a b d) 9) =
      Address.margin t (signer p [a,b,d]) (OwnerThree.other p [a,b,d]) (OwnerPair.program p [a,b,d] len)

def Agrees (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) (r : Runtime) :=
  OwnerTriple.Agrees s p [a,b,d] r ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩
    (owner s p a b d) (margin s p a b d) (target s p a b d) (message s p [a,b,d] len)

theorem child (h : Input s p a b d len r) (size : d.dataLen.toNat = 157)
    (room : 224 ≤ s.stackSp.toNat) (service : ChildService s p a b d len r) :
    OwnerThree.Linked s p [a,b,d] r (owner s p a b d) (margin s p a b d) (target s p a b d)
      len (message s p [a,b,d] len) :=
  ⟨view h,(length ..).trans size,room,service⟩

theorem close (h : Input s p a b d 8 r) (size : d.dataLen.toNat = 157)
    (room : 224 ≤ s.stackSp.toNat) (service : ChildService s p a b d 8 r)
    (tag : message s p [a,b,d] 8 = OwnerClose.tag) :
    Agrees s p a b d 8 r := by
  have link := child h size room service
  rw [tag] at link
  unfold Agrees
  rw [tag]
  exact OwnerCloseSpec.decisions link OwnerCloseSpec.request _

theorem move (h : Input s p a b d 17 r) (size : d.dataLen.toNat = 157)
    (room : 240+224 < s.stackSp.toNat) (aligned : s.stackSp.toNat % 8 = 0)
    (service : ChildService s p a b d 17 r)
    (tag : (message s p [a,b,d] 17).take 8 = [32,128,119,131,82,186,232,187])
    (direction : read (message s p [a,b,d] 17) 16 1 ≤ 1) : Agrees s p a b d 17 r :=
  OwnerMove.decisions (child h size (by omega) service)
    ⟨tag,(view h).length,direction⟩ (layout h room aligned)

theorem send (h : Input s p a b d 16 r) (size : d.dataLen.toNat = 1698)
    (room : 240+208 < s.stackSp.toNat) (aligned : s.stackSp.toNat % 8 = 0)
    (service : MarginService s p a b d 16 r)
    (tag : (message s p [a,b,d] 16).take 8 = [165,37,22,127,153,115,111,40]) :
    Agrees s p a b d 16 r :=
  OwnerSend.decisions ⟨view h,List.take_of_length_le (by rw [(view h).length];decide),
      by decide,tag,(length ..).trans size,by omega,signerKey h,service⟩
    (layout h room aligned)

end Program.BankLinked
