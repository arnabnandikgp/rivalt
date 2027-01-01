import LaneStartPublished

namespace Program.LaneStartSearch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck LaneStartWire
open AccountView (keyPtr dataPtr)
variable {s t u : SvmState} {r k ip b a pid n disc : Ptr} {reg market pos book price : Raw}
    {find : Find} {id : Key}

open OwnerScratch
def response (dest bump : Ptr) : SvmStep Ptr → Option (Key × UInt8)
  | .ok rc v => if rc == 0 then some (BankWire.identity (readPubkey v dest),v.readU8 bump) else none
  | .err _ _ => none

def bookArgs (s : SvmState) (r ip : Ptr) :=
  let base := s.stackSp-96
  let t := {s with stackSp := base}
  let u := pair (t.writeU64 (base+48) 0x6b6f6f62) base 0 (base+48) 4
  let v := pair u base 16 (dataPtr r+46) 32
  pair v base 32 (keyPtr ip) 32

def priceArgs (s : SvmState) (b : Ptr) :=
  let base := s.stackSp-80
  let t := {s with stackSp := base}
  let u := pair (t.writeU64 (base+32) 0x6563697270) base 0 (base+32) 5
  pair u base 16 (keyPtr b) 32

def bookStep (s : SvmState) (r ip : Ptr) :=
  let buf := s.stackSp-96
  tryFindProgramAddress buf 3 (dataPtr r+110) (buf+56) (buf+88) (bookArgs s r ip)

def priceStep (s : SvmState) (r b : Ptr) :=
  let buf := s.stackSp-80
  tryFindProgramAddress buf 2 (dataPtr r+110) (buf+40) (buf+72) (priceArgs s b)

def bookResult (s : SvmState) (r ip : Ptr) :=
  response (s.stackSp-96+56) (s.stackSp-96+88) (bookStep s r ip)

def priceResult (s : SvmState) (r b : Ptr) :=
  response (s.stackSp-80+40) (s.stackSp-80+72) (priceStep s r b)

theorem bookFrame (room : 96 ≤ s.stackSp.toNat) (ok : bookStep s r ip = .ok 0 t) :
    Frame s t 96 := by
  let base := s.stackSp-96
  have top : base.toNat+96 = s.stackSp.toNat := by
    unfold base
    rw [u64_sub_toNat_noWrap (by exact room),show (96:Ptr).toNat = 96 by rfl]
    omega
  have hi := s.stackSp.toNat_lt
  have start : Below s {s with stackSp := base} base := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 48 0x6b6f6f62 (by change base.toNat+48+8 ≤ _;omega)
  have first := writePair tag 0 (base+48) 4 (by change base.toNat+0+16 ≤ _;omega)
  have second := writePair first 16 (dataPtr r+46) 32 (by change base.toNat+16+16 ≤ _;omega)
  have third := writePair second 32 (keyPtr ip) 32 (by change base.toNat+32+16 ≤ _;omega)
  have fr : Frame s (bookArgs s r ip) 96 := ⟨top,third.keep,rfl⟩
  have addr : (base+56).toNat = base.toNat+56 := u64_add_ofNat_toNat_noWrap (k:=56) (by omega)
  have bump : (base+88).toNat = base.toNat+88 := u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  exact LaneEndFind.returned (dest:=base+56) (bump:=base+88) fr (by omega) (by omega) ok

theorem priceFrame (room : 80 ≤ s.stackSp.toNat) (ok : priceStep s r b = .ok 0 t) :
    Frame s t 80 := by
  let base := s.stackSp-80
  have top : base.toNat+80 = s.stackSp.toNat := by
    unfold base
    rw [u64_sub_toNat_noWrap (by exact room),show (80:Ptr).toNat = 80 by rfl]
    omega
  have hi := s.stackSp.toNat_lt
  have start : Below s {s with stackSp := base} base := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 32 0x6563697270 (by change base.toNat+32+8 ≤ _;omega)
  have first := writePair tag 0 (base+32) 5 (by change base.toNat+0+16 ≤ _;omega)
  have second := writePair first 16 (keyPtr b) 32 (by change base.toNat+16+16 ≤ _;omega)
  have fr : Frame s (priceArgs s b) 80 := ⟨top,second.keep,rfl⟩
  have addr : (base+40).toNat = base.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have bump : (base+72).toNat = base.toNat+72 := u64_add_ofNat_toNat_noWrap (k:=72) (by omega)
  exact LaneEndFind.returned (dest:=base+40) (bump:=base+72) fr (by omega) (by omega) ok

end Program.LaneStartSearch
