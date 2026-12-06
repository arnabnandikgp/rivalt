"""Prepare concrete SDK-discovered allocations for the signed matched ramp fixture."""
import json
from workload import Book,Engine,HERE,admission,table
from policies import preview_menu,policy


def main():
    enc={}
    e=Engine()
    try:
        for n,k in ((3,2),(4,3),(6,3),(8,4)):
            store={}
            for buy in (True,False):
                bs=[];q=12
                for i in range(n):
                    spec=(2,8000,19,33,0,1,32,0)
                    raw={z:1000*z+(1 if buy else -1)*z*(z+(3 if buy else 5))//2 for z in range(1,13)}
                    valid=table(e,spec,True,buy,q,list(raw.items()))
                    bs.append(Book(i+1,"spline",spec,raw,valid,range(1,13)))
                t=(-4,24000,123,0,-3,8,64,0)
                allowed,cert=admission(e,t,buy,q,bs)
                limit=13000 if buy else 11000
                seeds=preview_menu(bs,q,k,buy,allowed,cert,4,limit)
                win,m=policy("sdk",bs,bs,q,k,8,buy,allowed,4,limit,seeds,32 if (n,k) in [(3,2),(6,3)] else 16)
                assert win and len(m.checked)<=32
                store["buy" if buy else "sell"]=[[dict(r).get(i+1,0) for i in range(n)] for r in m.checked]
            enc[f"{n}x{k}-sdk"]=store
    finally:e.close()
    p=HERE/"results/native-menus.json"
    p.write_text(json.dumps(enc,indent=2)+"\n")


if __name__=="__main__":main()
