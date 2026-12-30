import LaneEndEventWord

namespace Program.LaneEndReleaseEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts Governance EventBuffer FundBuffer
variable {b r m p : Ptr} {xs ys : Bytes} {cap n : Nat}

abbrev tag : Ptr := 0x1fc9f21f01871a34

def body (b m p r f prior n : Ptr) : SolanaM Unit := do
  let e := b+16
  let a := AccountView.dataPtr m
  memcpy (e+9) (a+10) 32
  memcpy (e+41) (AccountView.keyPtr p) 32
  memcpy (e+73) (AccountView.keyPtr m) 32
  memcpy (e+105) (a+42) 32
  storeU64 e 137 f
  storeU64 e 145 prior
  storeU64 e 153 0
  (do storeU64 e 161 (← loadU64 r 76))
  storeU64 e 169 0
  storeU64 e 177 n
  (do storeU64 e 185 (← loadU64 r 92))
  sysLogData b 1

theorem parts (m p r f prior n : Ptr) :
    LaneEndPay.logRelease m p r f prior n =
      (header 216 193 tag >>= fun b => body b m p r f prior n) := by
  simp only [LaneEndPay.logRelease,header,body,Owner.seed,GovernRole.assoc,CreateInvoke.pureBind,tag,UInt64.zero_add]

def payload (ma pos row : Raw) (f prior n : Ptr) :=
  encode 8 tag.toNat ++ [7] ++ field ma 10 32 ++ asBytes pos.account.key ++
    asBytes ma.account.key ++ field ma 42 32 ++ encode 8 f.toNat ++
    encode 8 prior.toNat ++ encode 8 0 ++ field row 76 8 ++ encode 8 0 ++ encode 8 n.toNat ++
    field row 92 8

variable {row : Raw} {f prior atoms : Ptr} {x y : LaneEndRule.State}

theorem matchesHost (sz : row.data.length = 100) (frac : f.toNat = x.money.fraction)
    (old : prior.toNat = x.money.prior) (paid : atoms.toNat = LaneEndMoney.credit x.money)
    (rest : read row.data 76 8 = y.money.prior) (seq : read row.data 92 8 = y.money.residualSeq) :
    payload ma pos row f prior atoms = LaneEndEvents.residual ma pos x y := by
  have first : encode 8 tag.toNat ++ [7] = [52,26,135,1,31,242,201,31,7] := rfl
  have bound := OwnerDelegate.readBound row.data 76 8
  have room := prior.toNat_lt
  rw [payload,first,LaneEndEvents.residual,← frac,← old,← paid,← rest,← seq,
    LaneEndEventWord.low _ room,LaneEndEventWord.low _ bound]
  have a : field row 76 8 = encode 8 (read row.data 76 8) :=
    LaneEndEventWord.slice _ _ _ (by omega)
  have q : field row 92 8 = encode 8 (read row.data 92 8) :=
    LaneEndEventWord.slice _ _ _ (by omega)
  simp only [a,q,List.append_assoc]

end Program.LaneEndReleaseEvent
