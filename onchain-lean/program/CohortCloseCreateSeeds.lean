import CohortCloseCreate
import MarketReservesFind
import CashVaultBuffer

namespace Program.CohortCloseCreateSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OwnerScratch (Below pair writeWord writePair)
open AccountView (keyPtr)
open BankSetupSearch (base Scratch)
open CohortCloseCreate (frozen settlement first)
variable {s t u v : SvmState} {g d r z sys pid ix : Ptr}

def receiptArgs (s : SvmState) (d ix : Ptr) :=
  let p := base s
  let t := {s with stackSp := p}
  let u := pair (t.writeU64 (p+145) 0x74706965636572) p 0 (p+145) 7
  let v := pair u p 16 (keyPtr d) 32
  let w := pair v p 32 (ix+8) 32
  let x := pair w p 48 (ix+51) 1
  pair (pair x p 64 (ix+52) 8) p 80 (ix+60) 8

def progressArgs (s : SvmState) (r : Ptr) :=
  let p := base s
  let t := {s with stackSp := p}
  let u := t.writeU64 (p+145) 0x5f74706965636572
  let v := (u.writeU32 (p+153) 0x74746573).writeU16 (p+157) 0x656c
  pair (pair v p 0 (p+145) 14) p 16 (keyPtr r) 32

theorem firstStep (s : SvmState) (g d r sys pid ix : Ptr) :
    frozen g d r sys pid ix s = first g r sys pid (base s) (receiptArgs s d ix) := rfl

theorem secondStep (s : SvmState) (g r z sys pid : Ptr) :
    settlement g r z sys pid s =
      MarketReserves.allocate g z sys pid pid 103 (base s) 2 (progressArgs s r) := rfl

theorem receipt (room : 160 ≤ s.stackSp.toNat) (d ix : Ptr) :
    Scratch s (receiptArgs s d ix) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x74706965636572 (by change (base s).toNat+145+8 ≤ _;omega)
  have a := writePair tag 0 (base s+145) 7 (by change (base s).toNat+0+16 ≤ _;omega)
  have c := writePair a 16 (keyPtr d) 32 (by change (base s).toNat+16+16 ≤ _;omega)
  have page := writePair c 32 (ix+8) 32 (by change (base s).toNat+32+16 ≤ _;omega)
  have off := writePair page 48 (ix+51) 1 (by change (base s).toNat+48+16 ≤ _;omega)
  have incarnation := writePair off 64 (ix+52) 8 (by change (base s).toNat+64+16 ≤ _;omega)
  exact ⟨room,writePair incarnation 80 (ix+60) 8 (by change (base s).toNat+80+16 ≤ _;omega),rfl⟩

theorem progress (room : 160 ≤ s.stackSp.toNat) (r : Ptr) :
    Scratch s (progressArgs s r) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have a := writeWord start 145 0x5f74706965636572 (by change (base s).toNat+145+8 ≤ _;omega)
  have c := RegisterLookup.writeFour a 153 0x74746573 (by change (base s).toNat+153+4 ≤ _;omega)
  have tag := CashVaultBuffer.writeHalf c 157 0x656c (by change (base s).toNat+157+2 ≤ _;omega)
  have t := writePair tag 0 (base s+145) 14 (by change (base s).toNat+0+16 ≤ _;omega)
  exact ⟨room,writePair t 16 (keyPtr r) 32 (by change (base s).toNat+16+16 ≤ _;omega),rfl⟩

end Program.CohortCloseCreateSeeds
